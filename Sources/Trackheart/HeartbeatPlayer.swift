import AVFAudio
import PulseKit

/// Plays `HeartbeatSound`, with enough players for the beats to overlap.
@MainActor
final class HeartbeatPlayer {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var sounds: [AVAudioPCMBuffer] = []
    private var beat = 0
    private var rest: Task<Void, Never>?

    func playBeat() {
        // A Mac with no sound output reports a rate of 0.
        guard engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 else { return }
        if !engine.isRunning {
            // Players still count as playing after their engine stops, and would then stay silent.
            for player in players { player.stop() }
            do { try engine.start() } catch { return }
        }
        let player = players[beat % players.count]
        let sound = sounds[beat / HeartbeatSound.beatsPerChord % sounds.count]
        player.scheduleBuffer(sound, at: nil, options: .interrupts)
        player.play()
        beat += 1

        // A running engine keeps the Mac awake, so stop it once the last beat has faded.
        rest?.cancel()
        rest = Task {
            try? await Task.sleep(for: .seconds(HeartbeatSound.duration + 1))
            if !Task.isCancelled { stop() }
        }
    }

    func stop() {
        rest?.cancel()
        engine.stop()
        beat = 0
    }

    /// Call once, before the first beat. Connecting to the Mac's sound takes a quarter of a second, which
    /// would make that beat late.
    func prepare() {
        _ = engine.outputNode.outputFormat(forBus: 0)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        sounds = HeartbeatSound.chords.map { chord in
            let samples = HeartbeatSound.samples(chord: chord, sampleRate: format.sampleRate)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
            buffer.frameLength = buffer.frameCapacity
            buffer.floatChannelData![0].update(from: samples, count: samples.count)
            return buffer
        }
        players = (0..<8).map { _ in
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            return player
        }
    }
}
