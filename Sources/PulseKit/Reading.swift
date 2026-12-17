import Foundation

/// One saved heart rate: everything shown between a finger settling and lifting or moving.
public struct Reading: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// When the number first appeared.
    public var date: Date
    /// The average over the whole reading.
    public var bpm: Double
    /// Seconds from the first number shown to the last.
    public var duration: Double

    public init(id: UUID = UUID(), date: Date, bpm: Double, duration: Double) {
        self.id = id
        self.date = date
        self.bpm = bpm
        self.duration = duration
    }
}

/// Turns the stream of statuses from a `PulseSession` into finished readings.
public struct ReadingCollector: Sendable {
    private var first: (time: Double, date: Date)?
    private var lastTime = 0.0
    private var sum = 0.0
    private var count = 0.0

    public init() {}

    /// Returns a reading at the moment it ends.
    public mutating func update(_ status: PulseStatus, at time: Double, now: Date = .now) -> Reading? {
        switch status {
        case .locked(let bpm):
            if first == nil { first = (time, now) }
            lastTime = time
            sum += bpm
            count += 1
            return nil
        case .collecting, .searching:
            // The same finger is still down, so the pulse may come back.
            return nil
        case .noFinger, .settling:
            return finish()
        }
    }

    /// Ends the current reading, if there is one.
    public mutating func finish() -> Reading? {
        guard let first else { return nil }
        let reading = Reading(date: first.date, bpm: sum / count, duration: lastTime - first.time)
        self = ReadingCollector()
        return reading
    }
}

/// Keeps readings in one file on disk.
public struct ReadingFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Returns no readings if the file does not exist yet.
    public func load() throws -> [Reading] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Reading].self, from: Data(contentsOf: url))
    }

    /// Replaces the file. Only this Mac user can open it.
    public func save(_ readings: [Reading]) throws {
        let files = FileManager.default
        try files.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(readings).write(to: url, options: .atomic)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// Renames a file that cannot be read, so that saving again does not destroy it.
    public func setAside(now: Date = .now) throws -> URL {
        let name = url.deletingPathExtension().lastPathComponent
        let kept = url.deletingLastPathComponent()
            .appending(path: "\(name)-unreadable-\(Int(now.timeIntervalSince1970)).json")
        try FileManager.default.moveItem(at: url, to: kept)
        return kept
    }
}

extension Sequence<Reading> {
    /// The readings as a spreadsheet, oldest first. The same in every language, so that files from
    /// different Macs match.
    public func csv(timeZone: TimeZone = .current) -> String {
        var date = Date.VerbatimFormatStyle(
            format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
            timeZone: timeZone, calendar: Calendar(identifier: .gregorian))
        date.locale = Locale(identifier: "en_US_POSIX")
        let rows = sorted { $0.date < $1.date }.map {
            "\($0.date.formatted(date)),\(Int($0.bpm.rounded())),\(Int($0.duration.rounded()))"
        }
        return (["Date,Heart rate (BPM),Duration (seconds)"] + rows).joined(separator: "\r\n") + "\r\n"
    }
}
