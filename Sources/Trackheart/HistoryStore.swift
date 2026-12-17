import Foundation
import Observation
import PulseKit

/// The saved readings. Saving is off until the user turns it on.
@MainActor
@Observable
final class HistoryStore {
    /// Newest first.
    private(set) var readings: [Reading] = []
    /// What went wrong, to show once.
    var failure: String?
    var isSaving: Bool {
        didSet { UserDefaults.standard.set(isSaving, forKey: Self.savingKey) }
    }

    @ObservationIgnored private let file: ReadingFile
    /// False when an unreadable history could not be moved out of the way, to avoid overwriting it.
    @ObservationIgnored private var canWrite = true
    private static let savingKey = "saveHistory"
    static let defaultURL = URL.applicationSupportDirectory.appending(path: "Trackheart/history.json")

    init(url: URL = defaultURL) {
        file = ReadingFile(url: url)
        isSaving = UserDefaults.standard.bool(forKey: Self.savingKey)
        do {
            readings = try file.load().sorted { $0.date > $1.date }
        } catch {
            do {
                let kept = try file.setAside().lastPathComponent
                failure = String(localized: "Your saved history couldn't be read. The file was kept as \(kept).")
            } catch {
                canWrite = false
                failure = error.localizedDescription
            }
        }
    }

    func add(_ reading: Reading) {
        guard isSaving else { return }
        replaceReadings(with: [reading] + readings)
    }

    func delete(_ ids: Set<Reading.ID>) {
        replaceReadings(with: readings.filter { !ids.contains($0.id) })
    }

    func deleteAll() {
        replaceReadings(with: [])
    }

    private func replaceReadings(with new: [Reading]) {
        guard canWrite else { return }
        do {
            try file.save(new)
            readings = new
        } catch {
            failure = error.localizedDescription
        }
    }
}
