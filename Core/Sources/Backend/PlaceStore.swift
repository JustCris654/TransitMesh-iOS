import Domain
import Foundation
import SwiftProtobuf
import os

/// The places of the map by cell, from memory, then from the disk, then from the backend.
public actor PlaceStore {
    public struct Saved: Sendable {
        public let places: [Place]
        /// `false`: the server ran without some of its feeds, whose stops can be back at any time.
        let isWhole: Bool
        let askedAt: Date

        /// Old ones are shown at once and asked again.
        public var isFresh: Bool { isWhole && 0..<PlaceStore.freshness ~= Date().timeIntervalSince(askedAt) }
    }

    struct Request {
        var task: Task<Void, Never>
        /// Those who wait for it. Each one hears the answer or leaves, whichever comes first.
        var callers: [UUID: CheckedContinuation<Result<Saved, any Error>, Never>] = [:]
    }

    private let client: BackendClient
    private let folder: URL
    private static let freshness: TimeInterval = 7 * 24 * 3600

    private var memory: [Cell: Saved] = [:]
    /// The cells in memory, the last used at the end.
    private var used: [Cell] = []
    /// About 10 MB. The centre of Rome is 1,400 places.
    private let memoryLimit = 20_000

    private(set) var requests: [Cell: Request] = [:]
    /// When `places(in:)` asked an old cell again.
    private var renewedAt: [Cell: Date] = [:]
    /// The shortest time between two of them: the server can run without one of its feeds for hours, or not answer.
    private let renewalPause: TimeInterval = 5 * 60

    /// `folder`: where the cells are kept between two launches.
    public init(client: BackendClient, folder: URL) {
        self.client = client
        self.folder = folder
    }

    /// What the phone already has, without the network.
    public func saved(_ cell: Cell) -> Saved? {
        guard let saved = memory[cell] ?? read(cell) else { return nil }
        remember(saved, for: cell)
        return saved
    }

    /// The places of an area, the nearest to its centre first. What the phone has is enough, also when it is old: then it
    /// is asked again, for the next time. Throws when some of them are neither here nor at the backend: the nearest one
    /// could be there. `isWhole`: `false` when some feeds were missing, and the nearest one could be theirs.
    public func places(in area: Area) async throws -> (places: [Place], isWhole: Bool) {
        var places: [Place] = []
        var isWhole = true
        try await withThrowingTaskGroup(of: Saved.self) { cells in
            for cell in Cell.covering(area) { cells.addTask { try await self.known(cell) } }
            for try await found in cells {
                places += found.places.filter { area.contains($0.coordinate) }
                isWhole = isWhole && found.isWhole
            }
        }
        let center = area.center
        places = places.map { (place: $0, distance: $0.coordinate.distance(to: center)) }
            // Two feeds can have a stop at the same point: the order must not change by itself.
            .sorted { ($0.distance, $0.place.id.feed, $0.place.id.stop) < ($1.distance, $1.place.id.feed, $1.place.id.stop) }
            .map(\.place)
        return (places, isWhole)
    }

    private func known(_ cell: Cell) async throws -> Saved {
        guard let saved = saved(cell) else { return try await answer(for: cell) }
        if !saved.isFresh, Date().timeIntervalSince(renewedAt[cell] ?? .distantPast) > renewalPause {
            renewedAt[cell] = Date()
            Task { try? await load(cell) }
        }
        return saved
    }

    /// Asks the backend and keeps the answer. Two calls for the same cell make one request,
    /// which stops when all of them are cancelled. One that is cancelled does not wait for the others.
    public func load(_ cell: Cell) async throws -> [Place] {
        try await answer(for: cell).places
    }

    private func answer(for cell: Cell) async throws -> Saved {
        try Task.checkCancellation()
        let caller = UUID()
        let answer = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                requests[cell, default: Request(task: Task { await ask(for: cell) })].callers[caller] = continuation
            }
        } onCancel: {
            Task { await leave(caller, of: cell) }
        }
        try Task.checkCancellation()
        return try answer.get()
    }

    private func leave(_ caller: UUID, of cell: Cell) {
        guard let continuation = requests[cell]?.callers.removeValue(forKey: caller) else { return }
        continuation.resume(returning: .failure(CancellationError()))
        if requests[cell]?.callers.isEmpty == true { requests.removeValue(forKey: cell)?.task.cancel() }
    }

    private func ask(for cell: Cell) async {
        let answer: Result<Saved, any Error>
        do {
            let (saved, message) = try await Self.fetch(cell, from: client)
            keep(saved, message, for: cell)
            answer = .success(saved)
        } catch {
            answer = .failure(error)
        }
        // A cancelled request is already forgotten, and another one can have its place.
        guard !Task.isCancelled, let request = requests.removeValue(forKey: cell) else { return }
        for caller in request.callers.values { caller.resume(returning: answer) }
    }

    private func keep(_ saved: Saved, _ message: Data, for cell: Cell) {
        remember(saved, for: cell)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var file = file(of: cell)
            try (header + message).write(to: file, options: .atomic)
            var values = URLResourceValues()
            values.contentModificationDate = saved.askedAt
            try file.setResourceValues(values)
        } catch {
            log.error("cell not saved: \(error)")
        }
    }

    @concurrent
    private static func fetch(_ cell: Cell, from client: BackendClient) async throws -> (Saved, message: Data) {
        // A place on the border is in the answer for both cells and belongs to one. The margin is for the rounding
        // of the bounds, which could leave it out of both.
        var area = cell.area
        let margin = 1e-9
        area.south -= margin
        area.west -= margin
        area.north += margin
        area.east += margin
        let answer = try await client.placeMessage(for: area, limit: nil)
        return (try Saved(answer, of: cell, askedAt: Date()), try answer.serializedBytes())
    }

    private func remember(_ saved: Saved, for cell: Cell) {
        memory[cell] = saved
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

    private func read(_ cell: Cell) -> Saved? {
        let file = file(of: cell)
        guard let content = try? Data(contentsOf: file) else { return nil }
        do {
            guard content.starts(with: header) else { throw BackendError.broken("other version or server") }
            let message = try Transitmesh_V1_ListPlacesInBboxResponse(serializedBytes: content.dropFirst(header.count))
            let askedAt = try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return try Saved(message, of: cell, askedAt: askedAt ?? .distantPast)
        } catch {
            log.error("saved cell deleted: \(error)")
            try? FileManager.default.removeItem(at: file)
            return nil
        }
    }
}

extension PlaceStore.Saved {
    fileprivate init(_ message: Transitmesh_V1_ListPlacesInBboxResponse, of cell: Cell, askedAt: Date) throws {
        places = try answered(message.places, Place.init).filter { Cell(containing: $0.coordinate) == cell }
        isWhole = message.unavailableFeeds.isEmpty
        self.askedAt = askedAt
    }
}
