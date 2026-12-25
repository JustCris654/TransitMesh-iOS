import Foundation

// A guidance goes on after the system has stopped the app.

extension Guide {
    /// To raise with every change of the types inside that this app could not read.
    private static let version = 2

    private struct Content: Codable {
        var version = Guide.version
        var guide: Guide
    }

    private struct Header: Decodable {
        var version: Int
    }

    public func saved() throws -> Data { try JSONEncoder().encode(Content(guide: self)) }

    /// `nil` when it was saved by another version of the app, or so long ago that nobody is on that journey any more. The
    /// next event finds the traveller again.
    public init?(saved data: Data, at now: Date) throws {
        guard try JSONDecoder().decode(Header.self, from: data).version == Self.version else { return nil }
        let guide = try JSONDecoder().decode(Content.self, from: data).guide
        guard now.timeIntervalSince(guide.now) < Settings.keep else { return nil }
        self = guide
    }
}
