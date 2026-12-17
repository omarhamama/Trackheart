import Foundation
import PulseKit
import Testing

@Suite struct HistoryTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let sara = Person(name: "Sara", isSaving: true)

    private func reading(_ bpm: Double, after seconds: Double = 0) -> Reading {
        Reading(date: start + seconds, bpm: bpm, duration: 12)
    }

    /// Runs `body` with a history file in a folder of its own.
    private func withFile(_ body: (HistoryFile) throws -> Void) throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try body(HistoryFile(url: folder.appending(path: "Trackheart/history.json")))
    }

    @Test func readingsStayWithTheirPerson() {
        var history = History(person: sara)
        history.add(reading(70))
        history.addPerson(named: "Ali")
        let ali = history.currentID
        history.setSaving(true, for: ali)
        history.add(reading(80, after: 60))
        history.add(reading(82, after: 120))
        #expect(history.readings(for: sara.id).map(\.bpm) == [70])
        #expect(history.readings(for: ali).map(\.bpm) == [82, 80])
        history.select(sara.id)
        history.add(reading(71, after: 180))
        #expect(history.readings(for: sara.id).map(\.bpm) == [71, 70])
        #expect(history.readings(for: ali).count == 2)
    }

    /// One person turning saving on must not start keeping someone else's heart rate.
    @Test func everyoneDecidesAboutSavingForThemselves() {
        var history = History(person: sara)
        history.addPerson(named: "Ali")
        history.add(reading(80))
        #expect(!history.current.isSaving)
        #expect(history.readings(for: history.currentID).isEmpty)
        #expect(history.readings(for: sara.id).isEmpty)
    }

    @Test func namesMustBeNewAndNotEmpty() {
        var history = History(person: sara)
        for name in ["", "  \n", "Sara", " sara ", "SÁRA"] { history.addPerson(named: name) }
        #expect(history.people.map(\.name) == ["Sara"])
        history.addPerson(named: "  عمر ")
        #expect(history.people.map(\.name) == ["Sara", "عمر"])
        history.rename(sara.id, to: "عمر")
        #expect(history.people[0].name == "Sara")
        history.rename(sara.id, to: "SARA")
        #expect(history.people[0].name == "SARA")
    }

    @Test func deletingSomeoneDeletesOnlyTheirReadings() {
        var history = History(person: sara)
        history.add(reading(70))
        history.addPerson(named: "Ali")
        let ali = history.currentID
        history.setSaving(true, for: ali)
        history.add(reading(80))
        history.deletePerson(ali)
        #expect(history.people == [sara])
        #expect(history.currentID == sara.id)
        #expect(history.readings(for: ali).isEmpty)
        #expect(history.readings(for: sara.id).count == 1)
        history.deletePerson(sara.id)
        #expect(history.people == [sara])
    }

    @Test func fileKeepsEveryonePrivately() throws {
        try withFile { file in
            #expect(try file.load(firstPerson: sara) == nil)
            var history = History(person: sara)
            history.add(reading(71.5))
            history.addPerson(named: "Ali")
            try file.save(history)
            #expect(try file.load(firstPerson: Person(name: "Me")) == history)
            let mode = try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? Int
            #expect(mode == 0o600)
        }
    }

    @Test func opensHistoryFromVersion020() throws {
        try withFile { file in
            try FileManager.default.createDirectory(
                at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let old = """
                [{"bpm": 90, "date": "2026-12-17T13:31:36Z", "duration": 38.75,
                  "id": "CF40BA27-06BF-4AEF-9AE3-927EC634AD2A"}]
                """
            try Data(old.utf8).write(to: file.url)
            let history = try #require(try file.load(firstPerson: sara))
            #expect(history.people == [sara])
            #expect(history.readings(for: sara.id).map(\.bpm) == [90])
        }
    }

    @Test func unreadableFileIsKept() throws {
        try withFile { file in
            try FileManager.default.createDirectory(
                at: file.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("not a history".utf8).write(to: file.url)
            #expect(throws: (any Error).self) { try file.load(firstPerson: sara) }
            let kept = try file.setAside()
            #expect(try String(contentsOf: kept, encoding: .utf8) == "not a history")
            #expect(try file.load(firstPerson: sara) == nil)
        }
    }

    @Test func csvIsOldestFirstWithPlainDigitsAndSafeNames() throws {
        var history = History(person: sara)
        history.add(reading(80.4, after: 3600))
        history.add(reading(71.5))
        history.addPerson(named: "Ali \"Al\", Jr")
        let ali = history.currentID
        history.setSaving(true, for: ali)
        history.add(reading(65, after: 1800))
        let qatar = try #require(TimeZone(identifier: "Asia/Qatar"))
        #expect(history.csv(timeZone: qatar) == """
            Name,Date,Heart rate (BPM),Duration (seconds)\r
            Sara,2027-01-15 11:00:00,72,12\r
            "Ali ""Al"", Jr",2027-01-15 11:30:00,65,12\r
            Sara,2027-01-15 12:00:00,80,12\r

            """)
        #expect(history.csv(for: ali, timeZone: qatar).split(separator: "\r\n").count == 2)
    }
}
