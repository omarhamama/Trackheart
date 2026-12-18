import PulseKit
import Testing

private func lockedRate(_ session: PulseSession) -> Double? {
    if case .locked(let bpm) = session.status { bpm } else { nil }
}

/// Plays the finger into a fresh session and returns every heart rate it showed along the way.
private func readings(from finger: SimulatedFinger) -> [Double] {
    var session = PulseSession()
    return finger.frames().compactMap { frame in
        session.ingest(frame)
        return lockedRate(session)
    }
}

@Suite struct PulseSessionTests {
    /// A faint signal may come and go, but a number must appear and must be right whenever it shows.
    @Test(arguments: [60.0, 72, 90, 110, 125, 150], 1...3)
    func findsTheRate(bpm: Double, seed: UInt64) {
        let shown = readings(from: SimulatedFinger(bpm: bpm, pulse: 2.5, seed: seed))
        #expect(!shown.isEmpty)
        #expect(shown.allSatisfy { abs($0 - bpm) < 6 })
    }

    /// The failure that matters most: a heart rate shown when there is no pulse in the signal.
    @Test(arguments: 1...30)
    func staysSilentWithoutAPulse(seed: UInt64) {
        #expect(readings(from: SimulatedFinger(bpm: nil, seed: seed)).isEmpty)
    }

    /// Breathing under a still hand reaches the force reading as regular steps of whole grams,
    /// which earlier versions took for a steady heart rate.
    @Test(arguments: [0.15, 0.25, 0.4], 1...6)
    func doesNotMistakeBreathingForAPulse(rate: Double, seed: UInt64) {
        let finger = SimulatedFinger(
            bpm: nil, breathing: 2, breathingRate: rate, drift: 0.02, seed: seed)
        #expect(readings(from: finger).isEmpty)
    }

    /// The trackpad's area reading ticks about 250 times a minute by itself. That is three times 83
    /// and twice 125, and earlier versions showed those rates for it.
    @Test(arguments: 1...8)
    func doesNotMistakeTheTrackpadsTickForAPulse(seed: UInt64) {
        #expect(readings(from: SimulatedFinger(bpm: nil, areaTick: 0.003, seed: seed)).isEmpty)
    }

    @Test(arguments: [72.0, 112], 1...4)
    func findsTheRateOverTheTrackpadsTick(bpm: Double, seed: UInt64) {
        let shown = readings(from: SimulatedFinger(bpm: bpm, pulse: 2.5, areaTick: 0.003, seed: seed))
        #expect(!shown.isEmpty)
        #expect(shown.allSatisfy { abs($0 - bpm) < 6 })
    }

    @Test func staysSilentUnderADeadWeight() {
        var session = PulseSession()
        for i in 0..<6000 {
            let contact = TouchContact(id: 1, force: 100, area: 1, x: 50, y: 50)
            session.ingest(TouchFrame(time: Double(i) * 0.008, contacts: [contact]))
            #expect(lockedRate(session) == nil)
        }
    }

    @Test func liftingTheFingerClearsEverything() {
        var session = PulseSession()
        for frame in SimulatedFinger(pulse: 4).frames() { session.ingest(frame) }
        #expect(lockedRate(session) != nil)
        session.ingest(TouchFrame(time: 1061, contacts: []))
        #expect(session.status == .noFinger)
        #expect(session.trace.isEmpty)
        #expect(session.contact == nil)
    }

    @Test func movingTheFingerStartsOver() throws {
        var session = PulseSession()
        for frame in SimulatedFinger(pulse: 4).frames() { session.ingest(frame) }
        var contact = try #require(session.contact)
        let time = try #require(session.trace.last).time
        contact.x += 5
        session.ingest(TouchFrame(time: time + 0.008, contacts: [contact]))
        #expect(session.status == .settling)
    }
}
