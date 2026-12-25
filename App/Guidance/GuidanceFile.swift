import Domain
import Foundation
import Guidance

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

    private let url: URL
    /// One change of the file after the other.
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

    func write(_ guide: Guide, from source: GuidanceSession.Source, card: String?) {
        let arrival = guide.journey.legs[guide.journey.legs.count - 1].arrival.best.instant
        let head = Head(source: source, arrival: arrival, card: card)
        after { [url] in await Self.write(guide, head, to: url) }
    }

    func remove() {
        after { [url] in try? FileManager.default.removeItem(at: url) }
    }

    private func after(_ change: @escaping () async -> Void) {
        work = Task { [work] in
            await work?.value
            await change()
        }
    }

    /// Up to 700 kilobytes. Without room on the phone the guidance goes on, and is only lost with the app.
    @concurrent
    private nonisolated static func write(_ guide: Guide, _ head: Head, to url: URL) async {
        guard let head = try? JSONEncoder().encode(head), let state = try? guide.saved() else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? (head + Data("\n".utf8) + state).write(to: url, options: .atomic)
    }
}
