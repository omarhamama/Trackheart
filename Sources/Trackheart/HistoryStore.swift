import Foundation
import Observation
import PulseKit

/// The people who use the app and their saved readings, kept in step with the file on disk.
@MainActor
@Observable
final class HistoryStore {
    private(set) var history: History
    /// What went wrong, to show once.
    var failure: String?

    @ObservationIgnored private let file: HistoryFile
    /// False when an unreadable history could not be moved out of the way, to avoid overwriting it.
    @ObservationIgnored private var canWrite = true
    /// Where version 0.2.0, which had no people, kept its saving switch.
    private static let oldSavingKey = "saveHistory"
    static let defaultURL = URL.applicationSupportDirectory.appending(path: "Trackheart/history.json")

    init(url: URL = defaultURL) {
        file = HistoryFile(url: url)
        let name = String(localized: "Me")
        let person = Person(name: name, isSaving: UserDefaults.standard.bool(forKey: Self.oldSavingKey))
        do {
            history = try file.load(firstPerson: person) ?? History(person: person)
        } catch {
            history = History(person: Person(name: name))
            do {
                let kept = try file.setAside().lastPathComponent
                failure = String(localized: "Your saved history couldn't be read. The file was kept as \(kept).")
            } catch {
                canWrite = false
                failure = error.localizedDescription
            }
        }
    }

    /// Changes the history and the file together, or neither.
    func update(_ change: (inout History) -> Void) {
        var new = history
        change(&new)
        guard canWrite, new != history else { return }
        do {
            try file.save(new)
            history = new
            if file.url == Self.defaultURL { UserDefaults.standard.removeObject(forKey: Self.oldSavingKey) }
        } catch {
            failure = error.localizedDescription
        }
    }
}
