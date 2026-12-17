import CMultitouch
import PulseKit

/// Live frames from the Force Touch trackpad.
enum TrackpadReader {
    enum Failure: Error {
        case frameworkUnavailable, noForceTrackpad, couldNotStart
    }

    static let frames = channel.stream
    private static let channel = AsyncStream.makeStream(
        of: TouchFrame.self, bufferingPolicy: .bufferingNewest(250))

    /// Safe to call again, which restarts the trackpad connection.
    static func start() throws(Failure) {
        // Runs on a thread owned by the framework, so it only copies the data and hands it over.
        let result = MTReaderStart { contacts, count, time in
            let touching = UnsafeBufferPointer(start: contacts, count: Int(count))
                .filter { $0.state == 3 || $0.state == 4 }
                .map {
                    TouchContact(id: Int($0.identifier), force: Double($0.force), area: Double($0.size),
                                 x: Double($0.xMillimeters), y: Double($0.yMillimeters))
                }
            TrackpadReader.channel.continuation.yield(TouchFrame(time: time, contacts: touching))
        }
        switch result {
        case MTStartOK: return
        case MTStartFrameworkUnavailable: throw .frameworkUnavailable
        case MTStartNoForceTrackpad: throw .noForceTrackpad
        default: throw .couldNotStart
        }
    }
}
