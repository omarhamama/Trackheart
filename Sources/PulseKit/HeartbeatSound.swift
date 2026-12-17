import Foundation

/// The sound of one heartbeat: the heart's low double thump with a soft chord over it. The notes ring
/// for longer than a beat lasts, so every beat sounds over the end of the ones before it.
public enum HeartbeatSound {
    /// As MIDI note numbers: A minor 7, F major 7, C major 7, G major.
    public static let chords = [[57, 64, 67, 72], [53, 60, 64, 69], [48, 55, 64, 71], [55, 62, 67, 71]]
    public static let beatsPerChord = 4
    public static let duration = 2.0

    public static func samples(chord: [Int], sampleRate: Double) -> [Float] {
        (0..<Int(duration * sampleRate)).map { i in
            let t = Double(i) / sampleRate
            var sound = thump(at: t, loudness: 0.4) + thump(at: t - 0.24, loudness: 0.22)
            for (order, note) in chord.enumerated() {
                // Rolled slightly from low to high, like a strummed chord.
                sound += tone(note, at: t - 0.025 * Double(order))
            }
            let fadeOut = min(1, (duration - t) / 0.1)
            return Float(sound * fadeOut)
        }
    }

    /// Falls from 130 to 60 Hz, which small speakers can still play.
    private static func thump(at t: Double, loudness: Double) -> Double {
        guard t > 0 else { return 0 }
        let fall = 0.035
        let cycles = 60 * t + 70 * fall * (1 - exp(-t / fall))
        return loudness * min(1, t / 0.004) * exp(-t / 0.07) * sin(2 * .pi * cycles)
    }

    private static func tone(_ note: Int, at t: Double) -> Double {
        guard t > 0 else { return 0 }
        let frequency = 440 * pow(2, Double(note - 69) / 12)
        let wave = sin(2 * .pi * frequency * t) + 0.25 * sin(4 * .pi * frequency * t)
        return 0.045 * min(1, t / 0.01) * exp(-t / 0.5) * wave
    }
}
