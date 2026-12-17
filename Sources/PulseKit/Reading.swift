import Foundation

/// One saved heart rate: everything shown between a finger settling and lifting or moving.
public struct Reading: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// Whose it is. Missing only in files from version 0.2.0, which had no people.
    public var personID: Person.ID?
    /// When the number first appeared.
    public var date: Date
    /// The average over the whole reading.
    public var bpm: Double
    /// Seconds from the first number shown to the last.
    public var duration: Double

    public init(
        id: UUID = UUID(), personID: Person.ID? = nil, date: Date, bpm: Double, duration: Double
    ) {
        self.id = id
        self.personID = personID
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
