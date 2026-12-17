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
}
