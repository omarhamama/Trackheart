import AppKit
import Observation
import PulseKit

@MainActor
@Observable
final class HeartModel {
    /// Where the frames come from. Set by launch arguments, see README.
    struct Options {
        var replay: URL?
        var record: URL?

        init(arguments: [String] = CommandLine.arguments) {
            func url(after flag: String) -> URL? {
                guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
                return URL(filePath: arguments[i + 1])
            }
            replay = url(after: "--replay")
            record = url(after: "--record")
        }
    }

    private(set) var status: PulseStatus = .noFinger
    /// The latest heart rate, kept on screen after the finger lifts.
    private(set) var lastRate: Int?
    /// Whole grams, or nil with no finger down.
    private(set) var force: Int?
    private(set) var extraFingers = false
    /// Goes up by one at the measured heart rate, to drive the heart animation. It keeps the rate,
    /// not the moment of each beat, which the signal is too faint to show.
    private(set) var beatCount = 0
    private(set) var failure: String?
    let isReplay: Bool

    /// Read by the waveform on every display refresh, so it is deliberately not observed: changes
    /// here arrive 125 times a second.
    @ObservationIgnored private(set) var session = PulseSession()
    @ObservationIgnored private var nextBeat = 0.0
    private let options: Options

    init(options: Options = Options()) {
        self.options = options
        isReplay = options.replay != nil
    }

    var isLocked: Bool {
        if case .locked = status { true } else { false }
    }

    func run() async {
        do {
            let recorder = try options.record.map(Recorder.init)
            let frames: AsyncStream<TouchFrame>
            if let replay = options.replay {
                frames = try Recording.replay(replay)
            } else {
                try TrackpadReader.start()
                frames = TrackpadReader.frames
            }
            for await frame in frames {
                recorder?.append(frame)
                handle(frame)
            }
        } catch TrackpadReader.Failure.noForceTrackpad {
            failure = String(localized: "This needs a Force Touch trackpad, and none is connected.")
        } catch let error as TrackpadReader.Failure {
            failure = String(localized: "macOS would not share the trackpad's force data (\(String(describing: error))).")
        } catch {
            failure = error.localizedDescription
        }
    }

    /// The trackpad connection can go quiet across sleep, so reopen it on wake.
    func restartAfterWake() async {
        guard !isReplay else { return }
        for await _ in NSWorkspace.shared.notificationCenter
            .notifications(named: NSWorkspace.didWakeNotification).map({ _ in () }) {
            try? TrackpadReader.start()
        }
    }

    private func handle(_ frame: TouchFrame) {
        session.ingest(frame)
        status = session.status
        force = session.contact.map { Int($0.force) }
        extraFingers = session.contactCount > 1
        if case .locked(let bpm) = session.status {
            lastRate = Int(bpm.rounded())
            if frame.time >= nextBeat {
                beatCount += 1
                nextBeat = max(nextBeat + 60 / bpm, frame.time)
            }
        }
    }
}
