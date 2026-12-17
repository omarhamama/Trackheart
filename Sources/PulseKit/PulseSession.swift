import Foundation

public enum PulseStatus: Equatable, Sendable {
    case noFinger
    /// The finger just landed or moved; waiting for it to steady.
    case settling
    /// Listening for a pulse. It may be found at any point from about a third of the way, 0...1.
    case collecting(progress: Double)
    /// Listened for as long as it helps, and no pulse stands out from the noise.
    case searching
    case locked(bpm: Double)
}

/// Follows one finger through a stream of trackpad frames and reports its pulse.
public struct PulseSession: Sendable {
    public struct Tuning: Sendable {
        /// Seconds of signal before the first estimate, and the most an estimate looks back on.
        public var minWindow = 15.0
        public var maxWindow = 40.0
        public var evaluationInterval = 0.5
        /// How strong an estimate must be to count, and how weak it may get once locked.
        public var lockStrength = 1.0
        public var holdStrength = 0.7
        /// Seconds of agreeing estimates needed to lock, and how closely they must agree.
        public var agreementTime = 3.0
        public var agreementSpread = 0.08
        /// Seconds without a usable estimate before a lock is dropped.
        public var lockTimeout = 4.0
        /// A jump past either of these is the hand moving, not a pulse. Grams and millimeters.
        public var forceJump = 18.0
        public var positionJump = 1.5
        /// Seconds ignored after the finger lands or moves.
        public var settleTime = 1.0
        public init() {}
    }

    public struct TracePoint: Equatable, Sendable {
        public var time: Double
        public var value: Double
    }

    public private(set) var status: PulseStatus = .noFinger
    /// Latest estimate, whether or not it was trusted.
    public private(set) var estimate: PulseEstimate?
    public private(set) var contact: TouchContact?
    public private(set) var contactCount = 0
    /// Contact area with drift and jitter removed, for drawing. Noise included: at this size single
    /// beats are not reliably visible in it.
    public private(set) var trace: [TracePoint] = []

    private struct Sample {
        var time, area: Double
    }

    private let tuning: Tuning
    private var samples: [Sample] = []
    private var display = DisplayFilter()
    private var restingForce = 0.0, restingX = 0.0, restingY = 0.0
    private var usableFrom = 0.0
    private var lastEvaluation = 0.0
    private var lastGoodEstimate = 0.0
    private var recent: [(time: Double, bpm: Double)] = []
    private static let traceLength = 10.0

    public init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    public mutating func ingest(_ frame: TouchFrame) {
        contactCount = frame.contacts.count
        guard let current = frame.contacts.first(where: { $0.id == contact?.id })
            ?? frame.contacts.max(by: { $0.force < $1.force })
        else {
            liftFinger()
            return
        }
        let gap = samples.last.map { frame.time - $0.time } ?? 0
        if current.id != contact?.id || gap > 0.25 || gap < 0 {
            land(current, at: frame.time)
        }
        contact = current

        trackMotion(of: current, at: frame.time)
        samples.append(Sample(time: frame.time, area: current.area))
        trace.append(TracePoint(time: frame.time, value: display.process(current.area)))
        dropOldData(at: frame.time)

        if frame.time - lastEvaluation >= tuning.evaluationInterval {
            lastEvaluation = frame.time
            evaluate(at: frame.time)
        }
    }

    // MARK: - Finger and motion

    private mutating func liftFinger() {
        guard contact != nil else { return }
        self = PulseSession(tuning: tuning)
    }

    private mutating func land(_ new: TouchContact, at time: Double) {
        self = PulseSession(tuning: tuning)
        contactCount = 1
        display.settle(at: new.area)
        (restingForce, restingX, restingY) = (new.force, new.x, new.y)
        usableFrom = time + tuning.settleTime
        lastEvaluation = time
        status = .settling
    }

    private mutating func trackMotion(of contact: TouchContact, at time: Double) {
        let moved = abs(contact.force - restingForce) > tuning.forceJump
            || hypot(contact.x - restingX, contact.y - restingY) > tuning.positionJump
        if moved {
            usableFrom = time + tuning.settleTime
            recent.removeAll()
            estimate = nil
            status = .settling
            // Start the drawing afresh too, or the jump would dwarf everything else for seconds.
            trace.removeAll()
            display.settle(at: contact.area)
        }
        // Follow slow drift with a time constant of about a third of a second.
        let follow = 1 / (0.35 * TouchFrame.rate)
        restingForce += follow * (contact.force - restingForce)
        restingX += follow * (contact.x - restingX)
        restingY += follow * (contact.y - restingY)
    }

    /// Trims a second at a time, so the arrays are not shifted on every frame.
    private mutating func dropOldData(at time: Double) {
        if let first = samples.first, time - first.time > tuning.maxWindow + 1 {
            samples.removeAll { time - $0.time > tuning.maxWindow }
        }
        if let first = trace.first, time - first.time > Self.traceLength + 1 {
            trace.removeAll { time - $0.time > Self.traceLength }
        }
    }

    // MARK: - Rate

    private mutating func evaluate(at time: Double) {
        let start = max(usableFrom, time - tuning.maxWindow)
        let length = time - start
        guard length > 0 else {
            status = .settling
            return
        }
        let waiting: PulseStatus = length < tuning.maxWindow - tuning.evaluationInterval
            ? .collecting(progress: length / tuning.maxWindow) : .searching
        guard length >= tuning.minWindow else {
            status = waiting
            return
        }

        estimate = PulseEstimator.estimate(Self.resample(samples.drop { $0.time < start }))

        var locked = false
        if case .locked = status { locked = true }
        let needed = locked ? tuning.holdStrength : tuning.lockStrength
        if let estimate, estimate.strength >= needed {
            recent.append((time, estimate.bpm))
            lastGoodEstimate = time
        } else if !locked {
            recent.removeAll()
        }
        recent.removeAll { time - $0.time > tuning.agreementTime + tuning.evaluationInterval / 2 }

        switch agreement() {
        case .agree(let bpm):
            status = .locked(bpm: bpm)
        case .disagree:
            status = waiting
        case .tooFew:
            // Keep the last answer through a brief dropout.
            if !locked || time - lastGoodEstimate > tuning.lockTimeout { status = waiting }
        }
    }

    private enum Agreement {
        case tooFew, disagree, agree(bpm: Double)
    }

    /// Whether the recent estimates tell the same story, and if so, the middle one.
    private func agreement() -> Agreement {
        let expected = Int(tuning.agreementTime / tuning.evaluationInterval)
        guard recent.count >= expected * 3 / 4 else { return .tooFew }
        let sorted = recent.map(\.bpm).sorted()
        let median = sorted[sorted.count / 2]
        let spread = (sorted[sorted.count - 1] - sorted[0]) / median
        return spread <= tuning.agreementSpread ? .agree(bpm: median) : .disagree
    }

    /// Averages area readings onto an even, slower grid. Averaging also recovers detail finer than
    /// the sensor's own steps.
    private static func resample(_ samples: ArraySlice<Sample>) -> [Double] {
        guard let first = samples.first, let last = samples.last else { return [] }
        let count = Int((last.time - first.time) * PulseEstimator.rate)
        guard count > 0 else { return [] }
        var sums = [Double](repeating: 0, count: count)
        var counts = sums
        for sample in samples {
            let i = min(count - 1, Int((sample.time - first.time) * PulseEstimator.rate))
            sums[i] += sample.area
            counts[i] += 1
        }
        var value = first.area
        return sums.indices.map { i in
            if counts[i] > 0 { value = sums[i] / counts[i] }
            return value
        }
    }
}
