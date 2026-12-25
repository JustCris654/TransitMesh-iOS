import Domain
import Foundation
import Guidance
import Synchronization

/// `guidance.json`: the guidance under way, to go on after the system has stopped the app.
final class GuidanceFile {
    /// The first line. The rest is what the guide gives.
    nonisolated struct Head: Codable {
        var source: GuidanceSession.Source
        /// Until then the traveller is on the way.
        var arrival: Date
        /// The Live Activity of this guidance, once there is one.
        var card: String?
    }

    private nonisolated let url: URL
    /// How many guidances have ended. What was still to be written for one of them does not bring the file back.
    private nonisolated let ended = Mutex(0)
    /// One state after the other.
    private var work: Task<Void, Never>?

    init(folder: URL) {
        url = folder.appending(path: "guidance.json")
    }

    /// Also when it cannot be read.
    var exists: Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    /// `head` `nil`: another version of the app wrote it.
    func read() -> (head: Head?, guide: Data)? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let line = data.prefix { $0 != UInt8(ascii: "\n") }
        return (try? JSONDecoder().decode(Head.self, from: Data(line)), Data(data.dropFirst(line.count + 1)))
    }

    /// The first state, before the traveller sees that the guidance has begun: 3 ms on a Mac, for the longest journeys.
    func begin(_ guide: Guide, from source: GuidanceSession.Source) {
        save(guide, Head(source: source, arrival: guide.lastArrival, card: nil), after: ended.withLock(\.self))
    }

    /// Off the main thread.
    func write(_ guide: Guide, from source: GuidanceSession.Source, card: String?) {
        let head = Head(source: source, arrival: guide.lastArrival, card: card)
        let ended = ended.withLock(\.self)
        work = Task { @concurrent [work] in
            await work?.value
            save(guide, head, after: ended)
        }
    }

    /// At once. It waits at most for a file that is being written, not for a state that is still to be encoded.
    func remove() {
        ended.withLock {
            $0 += 1
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Up to 500 kilobytes. Without room on the phone the guidance goes on, and is only lost with the app.
    private nonisolated func save(_ guide: Guide, _ head: Head, after count: Int) {
        guard let head = try? JSONEncoder().encode(head), let state = try? guide.saved() else { return }
        ended.withLock {
            guard $0 == count else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? (head + Data("\n".utf8) + state).write(to: url, options: .atomic)
        }
    }
}

extension Guide {
    fileprivate var lastArrival: Date { journey.legs[journey.legs.count - 1].arrival.best.instant }
}
