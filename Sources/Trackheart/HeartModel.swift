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
        var history: URL?

        init(arguments: [String] = CommandLine.arguments) {
            func url(after flag: String) -> URL? {
                guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
                return URL(filePath: arguments[i + 1])
            }
            replay = url(after: "--replay")
            record = url(after: "--record")
            history = url(after: "--history")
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
    /// Whether each of those beats makes a sound.
    var isSoundOn = UserDefaults.standard.object(forKey: "heartbeatSound") == nil
        || UserDefaults.standard.bool(forKey: "heartbeatSound") {
        didSet {
            UserDefaults.standard.set(isSoundOn, forKey: "heartbeatSound")
            if !isSoundOn { player.stop() }
        }
    }
    private(set) var failure: String?
    let isReplay: Bool
    let history: HistoryStore

    /// Read by the waveform on every display refresh, so it is deliberately not observed: changes
    /// here arrive 125 times a second.
    @ObservationIgnored private(set) var session = PulseSession()
    @ObservationIgnored private var nextBeat = 0.0
    @ObservationIgnored private var collector = ReadingCollector()
    private let options: Options
    private let player = HeartbeatPlayer()

    init(options: Options = Options()) {
        self.options = options
        isReplay = options.replay != nil
        history = HistoryStore(url: options.history ?? HistoryStore.defaultURL)
    }

    var isLocked: Bool {
        if case .locked = status { true } else { false }
    }

    func run() async {
        player.prepare()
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

    /// Saves a reading that is still going when the app quits.
    func finishReading() {
        save(collector.finish())
    }

    private func save(_ reading: Reading?) {
        // A replay is not the user's pulse now, so it stays out of their own history.
        guard let reading, !isReplay || options.history != nil else { return }
        history.update { $0.add(reading) }
    }

    // MARK: - People

    func switchPerson(to id: Person.ID) {
        guard id != history.history.currentID else { return }
        changePerson { $0.select(id) }
    }

    func addPerson(named name: String) {
        changePerson { $0.addPerson(named: name) }
    }

    func deletePerson(_ id: Person.ID) {
        changePerson { $0.deletePerson(id) }
    }

    /// Ends the reading in progress under the old name and starts afresh, so that one person's heart
    /// rate is never shown or saved as another's.
    private func changePerson(_ change: (inout History) -> Void) {
        finishReading()
        history.update(change)
        session = PulseSession()
        status = session.status
        lastRate = nil
    }

    // MARK: - Frames

    private func handle(_ frame: TouchFrame) {
        session.ingest(frame)
        status = session.status
        save(collector.update(session.status, at: frame.time))
        force = session.contact.map { Int($0.force) }
        extraFingers = session.contactCount > 1
        if case .locked(let bpm) = session.status {
            lastRate = Int(bpm.rounded())
            if frame.time >= nextBeat {
                beatCount += 1
                if isSoundOn { player.playBeat() }
                // Keep to the rhythm of the last beat, or start a new one after a break.
                let isLate = frame.time > nextBeat + 60 / bpm
                nextBeat = (isLate ? frame.time : nextBeat) + 60 / bpm
            }
        }
    }
}
