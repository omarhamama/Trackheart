import Foundation
import PulseKit
import Testing

@Suite struct ReadingTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func readings(from steps: [(Double, PulseStatus)]) -> [Reading] {
        var collector = ReadingCollector()
        return steps.compactMap { collector.update($0.1, at: $0.0, now: start + $0.0) }
    }

    @Test func savesOneAveragedReadingPerTouch() throws {
        let saved = readings(from: [
            (0, .settling), (1, .collecting(progress: 0.4)), (2, .locked(bpm: 70)), (3, .locked(bpm: 74)),
            (4, .collecting(progress: 0.9)), (5, .locked(bpm: 72)), (6, .noFinger), (7, .noFinger),
        ])
        let reading = try #require(saved.first)
        #expect(saved.count == 1)
        #expect(reading.bpm == 72)
        #expect(reading.duration == 3)
        #expect(reading.date == start + 2)
    }

    @Test func movingStartsANewReading() {
        let saved = readings(from: [
            (0, .locked(bpm: 70)), (1, .settling), (2, .locked(bpm: 80)), (3, .noFinger),
        ])
        #expect(saved.map(\.bpm) == [70, 80])
    }

    @Test func savesNothingWithoutAPulse() {
        #expect(readings(from: [(0, .settling), (1, .collecting(progress: 1)), (2, .searching), (3, .noFinger)]).isEmpty)
    }

    @Test func finishesAReadingInProgressOnce() {
        var collector = ReadingCollector()
        _ = collector.update(.locked(bpm: 66), at: 0)
        #expect(collector.finish()?.bpm == 66)
        #expect(collector.finish() == nil)
    }

    @Test func fileKeepsReadingsPrivately() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = ReadingFile(url: folder.appending(path: "Trackheart/history.json"))
        #expect(try file.load().isEmpty)
        let readings = [Reading(date: start, bpm: 71.5, duration: 12), Reading(date: start + 60, bpm: 80, duration: 4)]
        try file.save(readings)
        #expect(try file.load() == readings)
        let mode = try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func unreadableFileIsKept() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = ReadingFile(url: folder.appending(path: "history.json"))
        try Data("not a history".utf8).write(to: file.url)
        #expect(throws: (any Error).self) { try file.load() }
        let kept = try file.setAside()
        #expect(try String(contentsOf: kept, encoding: .utf8) == "not a history")
        #expect(try file.load().isEmpty)
    }

    @Test func csvIsOldestFirstWithPlainDigits() throws {
        let readings = [
            Reading(date: start + 3600, bpm: 80.4, duration: 9.6), Reading(date: start, bpm: 71.5, duration: 12),
        ]
        let qatar = try #require(TimeZone(identifier: "Asia/Qatar"))
        #expect(readings.csv(timeZone: qatar) == """
            Date,Heart rate (BPM),Duration (seconds)\r
            2027-01-15 11:00:00,72,12\r
            2027-01-15 12:00:00,80,10\r

            """)
    }
}
