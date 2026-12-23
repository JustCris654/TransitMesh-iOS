import Domain
import Foundation
import SwiftProtobuf
import os

/// The places of the map by cell, from memory, then from the disk, then from the backend.
public actor PlaceStore {
    public struct Saved: Sendable {
        public var places: [Place]
        /// Old ones are shown at once and asked again.
        public var isFresh: Bool
    }

    private struct Loaded {
        var places: [Place]
        var askedAt: Date
    }

    struct Request {
        var task: Task<[Place], any Error>
        /// How many callers wait for it.
        var callers = 0
    }

    private let client: BackendClient
    private let folder: URL
    private let freshness: TimeInterval = 7 * 24 * 3600

    private var memory: [Cell: Loaded] = [:]
    /// The cells in memory, the last used at the end.
    private var used: [Cell] = []
    /// About 10 MB. The centre of Rome is 1,400 places.
    private let memoryLimit = 20_000

    private(set) var requests: [Cell: Request] = [:]

    /// `folder`: where the cells are kept between two launches.
    public init(client: BackendClient, folder: URL) {
        self.client = client
        self.folder = folder
    }

    /// What the phone already has, without the network.
    public func saved(_ cell: Cell) -> Saved? {
        guard let loaded = memory[cell] ?? read(cell) else { return nil }
        remember(loaded, for: cell)
        return Saved(places: loaded.places, isFresh: 0..<freshness ~= Date().timeIntervalSince(loaded.askedAt))
    }

    /// Asks the backend and keeps the answer. Two calls for the same cell make one request,
    /// which stops when all of them are cancelled.
    public func load(_ cell: Cell) async throws -> [Place] {
        try Task.checkCancellation()
        var request = requests[cell] ?? Request(task: Task { try await ask(for: cell) })
        request.callers += 1
        requests[cell] = request
        let task = request.task
        return try await withTaskCancellationHandler {
            let places = try await task.value
            try Task.checkCancellation()
            return places
        } onCancel: {
            Task { await leave(task, for: cell) }
        }
    }

    private func leave(_ task: Task<[Place], any Error>, for cell: Cell) {
        guard requests[cell]?.task == task else { return }
        requests[cell]?.callers -= 1
        if requests[cell]?.callers == 0 {
            requests[cell] = nil
            task.cancel()
        }
    }

    private func ask(for cell: Cell) async throws -> [Place] {
        // A cancelled request is already forgotten, and another one can have its place.
        defer { if !Task.isCancelled { requests[cell] = nil } }
        let (places, file) = try await Self.fetch(cell, from: client)
        try Task.checkCancellation()
        remember(Loaded(places: places, askedAt: Date()), for: cell)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try (header + file).write(to: self.file(of: cell), options: .atomic)
        } catch {
            log.error("cell not saved: \(error)")
        }
        return places
    }

    @concurrent
    private static func fetch(_ cell: Cell, from client: BackendClient) async throws -> ([Place], file: Data) {
        // A place on the border is in the answer for both cells and belongs to one. The margin is for the rounding
        // of the bounds, which could leave it out of both.
        var area = cell.area
        let margin = 1e-9
        area.south -= margin
        area.west -= margin
        area.north += margin
        area.east += margin
        var answer = Transitmesh_V1_ListPlacesInBboxResponse()
        answer.places = try await client.placeMessages(in: area, limit: nil)
        return (try places(in: answer, of: cell), try answer.serializedBytes())
    }

    private static func places(in message: Transitmesh_V1_ListPlacesInBboxResponse, of cell: Cell) throws -> [Place] {
        try answered(message.places, Place.init).filter { Cell(containing: $0.coordinate) == cell }
    }

    private func remember(_ loaded: Loaded, for cell: Cell) {
        memory[cell] = loaded
        used.removeAll { $0 == cell }
        used.append(cell)
        var count = memory.values.reduce(0) { $0 + $1.places.count }
        while count > memoryLimit, used.count > 1 {
            count -= memory.removeValue(forKey: used.removeFirst())?.places.count ?? 0
        }
    }

    // MARK: Disk

    // A file is a line that says what it is, then the message of the backend: the fastest form to read of those
    // that were tried (1,400 places: 1.5 ms, as JSON 10 ms, as a binary property list 17 ms).

    /// Another version, or another server, makes the file useless. Change the number when the messages change.
    private var header: Data { Data("TransitMesh places 1 \(client.server.absoluteString)\n".utf8) }

    private func file(of cell: Cell) -> URL {
        folder.appending(path: "\(cell.x)-\(cell.y)")
    }

    private func read(_ cell: Cell) -> Loaded? {
        let file = file(of: cell)
        guard let content = try? Data(contentsOf: file) else { return nil }
        do {
            guard content.starts(with: header) else { throw BackendError.broken("other version or server") }
            let message = try Transitmesh_V1_ListPlacesInBboxResponse(serializedBytes: content.dropFirst(header.count))
            let askedAt = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return Loaded(places: try Self.places(in: message, of: cell), askedAt: askedAt ?? .distantPast)
        } catch {
            log.error("saved cell deleted: \(error)")
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }
}
