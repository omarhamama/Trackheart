import Foundation
import PulseKit

/// Trackpad sessions as CSV, one row per finger per frame. A row with only a time means no finger.
enum Recording {
    static let header = "time,id,force_g,area,x_mm,y_mm\n"

    static func rows(for frame: TouchFrame) -> String {
        let time = String(format: "%.4f", frame.time)
        guard !frame.contacts.isEmpty else { return "\(time),,,,,\n" }
        return frame.contacts.map {
            "\(time),\($0.id)," + String(format: "%.1f,%.5f,%.3f,%.3f\n", $0.force, $0.area, $0.x, $0.y)
        }.joined()
    }

    static func load(_ url: URL) throws -> [TouchFrame] {
        var frames: [TouchFrame] = []
        for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n").dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count == 6, let time = Double(fields[0]) else { continue }
            if frames.last?.time != time { frames.append(TouchFrame(time: time, contacts: [])) }
            if let id = Int(fields[1]), let force = Double(fields[2]), let area = Double(fields[3]),
               let x = Double(fields[4]), let y = Double(fields[5]) {
                frames[frames.count - 1].contacts.append(
                    TouchContact(id: id, force: force, area: area, x: x, y: y))
            }
        }
        return frames
    }

    /// Plays a recording back at the speed it was made.
    static func replay(_ url: URL) throws -> AsyncStream<TouchFrame> {
        let frames = try load(url)
        return AsyncStream { continuation in
            let task = Task.detached {
                let clock = ContinuousClock()
                let start = clock.now
                for frame in frames {
                    try await clock.sleep(until: start + .seconds(frame.time - frames[0].time))
                    continuation.yield(frame)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Writes frames to a CSV file as they arrive.
final class Recorder {
    private let file: FileHandle

    init(_ url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(Recording.header.utf8).write(to: url)
        file = try FileHandle(forWritingTo: url)
        try file.seekToEnd()
    }

    func append(_ frame: TouchFrame) {
        try? file.write(contentsOf: Data(Recording.rows(for: frame).utf8))
    }
}
