import Foundation
import PulseKit

/// Small repeatable random source, so a failing test fails the same way every time.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func gaussian() -> Double {
        let u = Double.random(in: 1e-12..<1, using: &self)
        let v = Double.random(in: 0..<1, using: &self)
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

/// A fingertip resting on a trackpad. The defaults are matched to a recording of a real fingertip
/// on an M1 Max MacBook Pro.
struct SimulatedFinger {
    var bpm: Double? = 70
    /// Peak height of the pulse in grams. The one part not measured directly: the real finger was
    /// about as easy to read as a simulated pulse of 1 to 1.5.
    var pulse = 1.5
    var restingForce = 100.0
    /// Beat-to-beat timing variation, as a fraction of the beat.
    var variability = 0.03
    var breathing = 0.5
    /// Breaths per second.
    var breathingRate = 0.25
    /// Random wandering of the force, grams per square root of a frame.
    var drift = 0.1
    var tremor = 0.1
    /// The reported force holds still until the real force has moved this far from it.
    var forceStick = 0.6
    var areaNoise = 0.010
    /// Height of the trackpad's own regular tick in the area reading, about 250 a minute. The real
    /// recordings show it at up to about 0.003.
    var areaTick = 0.0
    var seconds = 60.0
    var seed: UInt64 = 1

    func frames(startingAt start: Double = 1000) -> [TouchFrame] {
        var rng = SeededGenerator(seed: seed)
        var beatStart = -Double.random(in: 0..<1, using: &rng)
        var beatLength = 60 / (bpm ?? 60)
        var wander = 0.0
        var reported = restingForce
        let breathPhase = Double.random(in: 0..<(2 * .pi), using: &rng)
        let tremorRate = Double.random(in: 8...11, using: &rng)
        var frames: [TouchFrame] = []
        var t = 0.0
        while t < seconds {
            if t - beatStart >= beatLength {
                beatStart += beatLength
                beatLength = 60 / (bpm ?? 60) * (1 + variability * rng.gaussian())
            }
            // Main pressure wave plus the smaller reflected wave that follows it.
            let phase = (t - beatStart) / beatLength
            let wave = exp(-pow((phase - 0.2) / 0.12, 2)) + 0.4 * exp(-pow((phase - 0.5) / 0.15, 2))

            wander += drift * rng.gaussian()
            let force = restingForce + wander + (bpm == nil ? 0 : pulse * wave)
                + breathing * sin(2 * .pi * breathingRate * t + breathPhase)
                + tremor * sin(2 * .pi * tremorRate * t)
            reported += max(0, abs(force - reported) - forceStick) * (force > reported ? 1 : -1)
            // Contact area follows the true force, with noise of its own.
            let area = 1.8 + 0.0038 * (force - restingForce) + areaNoise * rng.gaussian()
                + areaTick * sin(2 * .pi * 250 / 60 * t)
            frames.append(TouchFrame(time: start + t, contacts: [
                TouchContact(id: 1, force: max(0, reported.rounded()), area: (area * 256).rounded() / 256,
                             x: 78 + 0.005 * rng.gaussian(), y: 48 + 0.005 * rng.gaussian()),
            ]))
            // Frames come every 8 ms, with one dropped now and then.
            t += Double.random(in: 0..<1, using: &rng) < 0.03 ? 0.016 : 0.008
        }
        return frames
    }
}
