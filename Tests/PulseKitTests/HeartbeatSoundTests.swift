import Foundation
import PulseKit
import Testing

struct HeartbeatSoundTests {
    let rate = 44100.0

    /// How much of one frequency is in a stretch of sound.
    func level(of frequency: Double, in sound: ArraySlice<Float>) -> Double {
        var (real, imaginary) = (0.0, 0.0)
        for (i, sample) in sound.enumerated() {
            let angle = 2 * .pi * frequency * Double(i) / rate
            real += Double(sample) * cos(angle)
            imaginary += Double(sample) * sin(angle)
        }
        return 2 * (real * real + imaginary * imaginary).squareRoot() / Double(sound.count)
    }

    @Test(arguments: HeartbeatSound.chords)
    func everyNoteOfTheChordSoundsTogether(chord: [Int]) {
        let sound = HeartbeatSound.samples(chord: chord, sampleRate: rate)
        // After the thumps, while the notes ring.
        let ringing = sound[Int(0.6 * rate)..<Int(0.9 * rate)]
        for note in chord {
            #expect(level(of: 440 * pow(2, Double(note - 69) / 12), in: ringing) > 0.005)
        }
        #expect(level(of: 1000, in: ringing) < 0.001)
    }

    @Test(arguments: [40.0, 70, 120, 200])
    func overlappingBeatsNeverDistort(bpm: Double) {
        let sounds = HeartbeatSound.chords.map { HeartbeatSound.samples(chord: $0, sampleRate: rate) }
        let gap = Int(60 / bpm * rate)
        var mix = [Float](repeating: 0, count: gap * 32 + sounds[0].count)
        for beat in 0..<32 {
            let sound = sounds[beat / HeartbeatSound.beatsPerChord % sounds.count]
            for (i, sample) in sound.enumerated() { mix[beat * gap + i] += sample }
        }
        #expect(mix.map(abs).max()! < 1)
    }

    @Test func startsAndEndsInSilence() {
        let sound = HeartbeatSound.samples(chord: HeartbeatSound.chords[0], sampleRate: rate)
        #expect(sound.first == 0)
        #expect(abs(sound.last!) < 0.0001)
    }
}
