import Foundation

/// Someone who uses the app on this Mac.
public struct Person: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// Whether this person's readings are kept. Everyone decides for themselves.
    public var isSaving: Bool

    public init(id: UUID = UUID(), name: String, isSaving: Bool = false) {
        self.id = id
        self.name = name
        self.isSaving = isSaving
    }
}

/// Everyone who uses the app, whose turn it is, and their saved readings. There is always at least
/// one person.
public struct History: Codable, Equatable, Sendable {
    public private(set) var people: [Person]
    public private(set) var currentID: Person.ID
    private var allReadings: [Reading]

    private enum CodingKeys: String, CodingKey {
        case people, currentID, allReadings = "readings"
    }

    /// A history with one person, who takes over any readings that belong to nobody.
    public init(person: Person, readings: [Reading] = []) {
        people = [person]
        currentID = person.id
        allReadings = readings
        adoptStrays()
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        people = try values.decode([Person].self, forKey: .people)
        currentID = try values.decode(Person.ID.self, forKey: .currentID)
        allReadings = try values.decode([Reading].self, forKey: .allReadings)
        guard let first = people.first else {
            throw DecodingError.dataCorruptedError(forKey: .people, in: values, debugDescription: "No people")
        }
        if !people.contains(where: { $0.id == currentID }) { currentID = first.id }
        adoptStrays()
    }

    private mutating func adoptStrays() {
        let known = Set(people.map(\.id))
        for i in allReadings.indices where allReadings[i].personID.map(known.contains) != true {
            allReadings[i].personID = people[0].id
        }
    }

    // MARK: - People

    public var current: Person {
        people.first { $0.id == currentID } ?? people[0]
    }

    /// The name as it would be stored, or nil if it is empty or someone else already has it.
    public func validName(_ name: String, for id: Person.ID? = nil) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let isTaken = people.contains {
            $0.id != id && $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        return name.isEmpty || isTaken ? nil : name
    }

    /// Adds someone and makes it their turn. Their readings are not saved until they say so.
    public mutating func addPerson(named name: String) {
        guard let name = validName(name) else { return }
        let person = Person(name: name)
        people.append(person)
        currentID = person.id
    }

    public mutating func select(_ id: Person.ID) {
        guard people.contains(where: { $0.id == id }) else { return }
        currentID = id
    }

    public mutating func rename(_ id: Person.ID, to name: String) {
        guard let i = people.firstIndex(where: { $0.id == id }), let name = validName(name, for: id) else { return }
        people[i].name = name
    }

    public mutating func setSaving(_ isSaving: Bool, for id: Person.ID) {
        guard let i = people.firstIndex(where: { $0.id == id }) else { return }
        people[i].isSaving = isSaving
    }

    /// Removes someone and all their readings. The last person stays.
    public mutating func deletePerson(_ id: Person.ID) {
        guard people.count > 1 else { return }
        people.removeAll { $0.id == id }
        allReadings.removeAll { $0.personID == id }
        if currentID == id { currentID = people[0].id }
    }

    // MARK: - Readings

    public var hasReadings: Bool { !allReadings.isEmpty }

    /// One person's readings, newest first.
    public func readings(for id: Person.ID) -> [Reading] {
        allReadings.filter { $0.personID == id }.sorted { $0.date > $1.date }
    }

    /// Keeps the reading for the current person, if they want theirs kept.
    public mutating func add(_ reading: Reading) {
        guard current.isSaving else { return }
        var reading = reading
        reading.personID = currentID
        allReadings.append(reading)
    }

    public mutating func deleteReadings(_ ids: Set<Reading.ID>) {
        allReadings.removeAll { ids.contains($0.id) }
    }

    public mutating func deleteAllReadings(for id: Person.ID) {
        allReadings.removeAll { $0.personID == id }
    }

    /// The readings as a spreadsheet, oldest first: one person's, or everyone's. Dates and digits are
    /// the same in every language, so that files from different Macs match.
    public func csv(for id: Person.ID? = nil, timeZone: TimeZone = .current) -> String {
        var date = Date.VerbatimFormatStyle(
            format: "\(year: .padded(4))-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits)",
            timeZone: timeZone, calendar: Calendar(identifier: .gregorian))
        date.locale = Locale(identifier: "en_US_POSIX")
        let names = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0.name) })
        let rows = allReadings
            .filter { id == nil || $0.personID == id }
            .sorted { $0.date < $1.date }
            .map { reading in
                let name = reading.personID.flatMap { names[$0] } ?? ""
                return "\(Self.quoted(name)),\(reading.date.formatted(date)),\(Int(reading.bpm.rounded())),\(Int(reading.duration.rounded()))"
            }
        return (["Name,Date,Heart rate (BPM),Duration (seconds)"] + rows).joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes text that would otherwise break the columns.
    private static func quoted(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
        return "\"" + text.replacing("\"", with: "\"\"") + "\""
    }
}

/// Keeps a history in one file on disk.
public struct HistoryFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// Returns nil if the file does not exist yet. A file from version 0.2.0 holds only readings,
    /// which become `firstPerson`'s.
    public func load(firstPerson: Person) throws -> History? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let readings = try? decoder.decode([Reading].self, from: data) {
            return History(person: firstPerson, readings: readings)
        }
        return try decoder.decode(History.self, from: data)
    }

    /// Replaces the file. Only this Mac user can open it.
    public func save(_ history: History) throws {
        let files = FileManager.default
        try files.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(history).write(to: url, options: .atomic)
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
