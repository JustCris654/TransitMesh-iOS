import Domain
import Foundation
import os

/// `SavedPlaces` on the disk: one JSON file of a few kilobytes, read and written in about a millisecond.
///
/// Every change reads the file, changes it and writes it, so that nothing old in the memory can replace what is there.
/// Not `Sendable`: two changes at the same time would lose one, so it belongs to one actor.
public struct SavedPlacesFile {
    /// Written by a later version of the app, which knows more: it is neither read nor changed.
    public struct NewerVersion: Error {}

    private struct Content: Codable {
        var version = SavedPlacesFile.version
        var places: SavedPlaces
    }

    private struct Header: Decodable {
        var version: Int
    }

    /// To raise with every change of the types inside that an older app, or this one, could not read.
    private static let version = 1

    private let folder: URL
    private var file: URL { folder.appending(path: "saved-places.json") }

    /// `folder`: made when something is saved.
    public init(folder: URL) {
        self.folder = folder
    }

    /// Empty when nothing is saved yet. A broken file is put aside with another name, and what is saved starts again.
    /// Throws when there is a file that must stay as it is, or that cannot be read now: `update` does not touch it.
    public func read() throws -> SavedPlaces {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return SavedPlaces()
        }
        do {
            guard try JSONDecoder().decode(Header.self, from: data).version <= Self.version else { throw NewerVersion() }
            return try JSONDecoder().decode(Content.self, from: data).places
        } catch let error as DecodingError {
            log.error("saved places put aside: \(error)")
            try FileManager.default.moveItem(at: file, to: folder.appending(path: "saved-places-broken-\(UUID()).json"))
            return SavedPlaces()
        }
    }

    /// The places after the change.
    public func update(_ change: (inout SavedPlaces) -> Void) throws -> SavedPlaces {
        var places = try read()
        change(&places)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Content(places: places)).write(to: file, options: .atomic)
        return places
    }
}
