import Foundation

/// Second-order Butterworth filter section.
struct Biquad {
    private let b0, b1, b2, a1, a2: Double
    private var z1 = 0.0
    private var z2 = 0.0

    enum Kind { case lowPass, highPass }

    init(_ kind: Kind, cutoff: Double, rate: Double) {
        let w = 2 * Double.pi * cutoff / rate
        let alpha = sin(w) / 2.0.squareRoot()
        let c = cos(w)
        let a0 = 1 + alpha
        switch kind {
        case .lowPass:
            b0 = (1 - c) / 2 / a0
            b1 = (1 - c) / a0
        case .highPass:
            b0 = (1 + c) / 2 / a0
            b1 = -(1 + c) / a0
        }
        b2 = b0
        a1 = -2 * c / a0
        a2 = (1 - alpha) / a0
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }

    /// Settles the filter as if `x` had been its input forever, so it starts without a jolt.
    mutating func settle(at x: Double) {
        let y = (b0 + b1 + b2) / (1 + a1 + a2) * x
        z1 = y - b0 * x
        z2 = b2 * x - a2 * y
    }
}

/// Live filter for drawing: removes drift and breathing below the pulse, and jitter above it.
struct DisplayFilter {
    private var highPass = Biquad(.highPass, cutoff: 0.6, rate: TouchFrame.rate)
    private var lowPass = Biquad(.lowPass, cutoff: 4, rate: TouchFrame.rate)

    mutating func settle(at x: Double) {
        highPass.settle(at: x)
        lowPass.settle(at: 0)
    }

    mutating func process(_ x: Double) -> Double {
        lowPass.process(highPass.process(x))
    }
}
