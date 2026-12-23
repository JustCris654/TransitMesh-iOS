import Backend
import Domain
import MapKit
import Network
import os

/// Brings the places of the visible area: by cells, and far out the most important ones of the whole area.
final class PlaceLoader {
    private static let atOnce = 4
    private static let overviewCount = 400
    private static let cellsInMemory = 60
    private static let rest = Duration.milliseconds(250)
    private static let retryAfter = Duration.seconds(20)

    private let store: PlaceStore
    private let backend: BackendClient
    private let onChange: () -> Void

    private(set) var index = PlaceIndex()

    /// The cells in sight, the nearest to the centre first.
    private var wanted: [Cell] = []
    private var fresh: Set<Cell> = []
    private var running: [Cell: Task<Void, Never>] = [:]
    private var failures: [Cell: BackendError] = [:]

    private var visible = MKMapRect.null
    private var isFar = false
    /// Where `index.overview` comes from.
    private var overviewRect = MKMapRect.null
    private var overview: Task<Void, Never>?
    private var overviewFailure: BackendError?

    private var pause: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var network: Task<Void, Never>?

    init(store: PlaceStore, backend: BackendClient, onChange: @escaping () -> Void) {
        self.store = store
        self.backend = backend
        self.onChange = onChange
        network = Task { [weak self] in
            for await path in NWPathMonitor() where path.status == .satisfied { self?.askAgain() }
        }
    }

    /// Why places in sight are missing.
    var failure: BackendError? {
        isFar ? overviewFailure : wanted.lazy.filter { self.index.cells[$0] == nil }.compactMap { self.failures[$0] }.first
    }

    var isLoading: Bool {
        isFar ? overview != nil : wanted.contains { index.cells[$0] == nil && failures[$0] == nil }
    }

    func mapMoves() {
        pause?.cancel()
    }

    func mapStopped(at rect: MKMapRect, zoom: Double) {
        pause?.cancel()
        let isFirst = visible.isNull
        pause = Task {
            // The first places come as soon as they can, the others when the map rests.
            if !isFirst { try? await Task.sleep(for: Self.rest) }
            if !Task.isCancelled { need(rect, zoom: zoom) }
        }
    }

    /// The map is gone: nobody waits for an answer.
    func stop() {
        wanted = []
        for task in [network, pause, retry, overview] + Array(running.values) { task?.cancel() }
    }

    private func need(_ rect: MKMapRect, zoom: Double) {
        visible = rect.intersection(.world)
        isFar = zoom < MapZoom.allPlaces
        wanted = isFar ? [] : Cell.covering(rect)
        for (cell, task) in running where !wanted.contains(cell) { task.cancel() }
        forgetFarCells()
        loadCells()
        loadOverview()
    }

    // MARK: Cells

    private func loadCells() {
        for cell in wanted where running.count < Self.atOnce {
            guard running[cell] == nil, !fresh.contains(cell), failures[cell] == nil else { continue }
            running[cell] = Task {
                await load(cell)
                running[cell] = nil
                loadCells()
            }
        }
    }

    private func load(_ cell: Cell) async {
        let signposter = MapSignposts.signposter
        let interval = signposter.beginInterval("Load cell", id: signposter.makeSignpostID(), "\(cell.x) \(cell.y)")
        defer { signposter.endInterval("Load cell", interval) }
        do {
            if index.cells[cell] == nil, let saved = await store.saved(cell) {
                await show(saved.places) { $0.cells[cell] = $1 }
                if saved.isFresh {
                    fresh.insert(cell)
                    return
                }
            }
            try Task.checkCancellation()
            let places = try await store.load(cell)
            await show(places) { $0.cells[cell] = $1 }
            fresh.insert(cell)
        } catch let error as BackendError {
            failures[cell] = error
            failed()
        } catch {}  // cancelled: nobody needs it
    }

    private func forgetFarCells() {
        guard index.cells.count > Self.cellsInMemory, let middle = wanted.first else { return }
        func distance(_ cell: Cell) -> Int { max(abs(cell.x - middle.x), abs(cell.y - middle.y)) }
        for cell in index.cells.keys.sorted(by: { distance($0) < distance($1) }).dropFirst(Self.cellsInMemory / 2) {
            index.cells[cell] = nil
            fresh.remove(cell)
        }
    }

    // MARK: Overview

    /// An overview serves until the map leaves its area, or is so close that the area has more to tell.
    private func loadOverview() {
        overview?.cancel()
        overview = nil
        overviewFailure = nil
        guard isFar, !overviewRect.contains(visible) || overviewRect.width > visible.width * 6 else { return }
        let rect = visible.grown(by: 0.5).intersection(.world)
        overview = Task {
            do {
                let places = try await backend.places(in: Area(rect), limit: Self.overviewCount)
                try Task.checkCancellation()
                overviewRect = rect
                overview = nil
                await show(places) { $0.overview = $1 }
            } catch let error as BackendError where !Task.isCancelled {
                overview = nil
                overviewFailure = error
                failed()
            } catch {}  // cancelled: a newer one is on its way, or nobody needs it
        }
    }

    // MARK: Both

    private func show(_ places: [Place], update: (inout PlaceIndex, PlaceGrid) -> Void) async {
        let signposter = MapSignposts.signposter
        let interval = signposter.beginInterval("Answer to dots", id: signposter.makeSignpostID(), "\(places.count) places")
        let grid = await PlaceGrid.make(places)
        update(&index, grid)
        onChange()
        signposter.endInterval("Answer to dots", interval)
    }

    private func failed() {
        onChange()
        guard retry == nil else { return }
        retry = Task {
            try? await Task.sleep(for: Self.retryAfter)
            guard !Task.isCancelled else { return }
            retry = nil
            askAgain()
        }
    }

    private func askAgain() {
        failures = failures.filter { !$0.value.isTemporary }
        loadCells()
        if overviewFailure?.isTemporary == true { loadOverview() }
    }
}
