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

    private(set) var index = PlaceIndex()
    var onNewPlaces: (() -> Void)?
    /// `failure` or `isLoading` can be different now.
    var onNewState: (() -> Void)?

    // What is in sight now, also while the map moves: `failure` and `isLoading` are always about this.
    private var visible = MKMapRect.null
    private var zoom = 0.0
    /// The nearest to the centre first. None far out.
    private var cellsInSight: [Cell] = []

    private var fresh: Set<Cell> = []
    private var running: [Cell: Task<Void, Never>] = [:]
    private var failures: [Cell: BackendError] = [:]

    /// The last overview that was asked: running, answered or failed.
    private var asked: (area: OverviewArea, task: Task<Void, Never>)?
    private var overviewFailure: BackendError?

    /// The map has just moved: nothing new is asked until this ends.
    private var pause: Task<Void, Never>?
    private var isFirst = true
    private var retry: Task<Void, Never>?
    private var network: Task<Void, Never>?

    init(store: PlaceStore, backend: BackendClient) {
        self.store = store
        self.backend = backend
        network = Task { [weak self] in
            for await path in NWPathMonitor() where path.status == .satisfied { self?.askAgain(onlyTemporary: true) }
        }
    }

    /// Why places in sight are missing.
    var failure: BackendError? {
        if isFar { return hasOverview ? nil : overviewFailure }
        return cellsInSight.lazy.filter { self.index.cells[$0] == nil }.compactMap { self.failures[$0] }.first
    }

    /// Places in sight are missing, and can still come.
    var isLoading: Bool {
        if isFar { return !hasOverview && overviewFailure == nil }
        return cellsInSight.contains { index.cells[$0] == nil && failures[$0] == nil }
    }

    func show(_ layers: MapLayers) {
        guard layers.hiddenModes != index.layers.hiddenModes else { return }
        index.layers = layers
        onNewPlaces?()
    }

    /// To be called at each step of a move. What is missing is asked when the map rests. A map that follows the
    /// traveller never does: it asks on the way.
    func mapMoves(to rect: MKMapRect, zoom: Double, isFollowing: Bool) {
        visible = rect.intersection(.world)
        self.zoom = zoom
        cellsInSight = isFar ? [] : Cell.covering(rect)
        if isFollowing, pause != nil { return }
        pause?.cancel()
        pause = Task {
            // The first places come as soon as they can.
            if !isFirst { try? await Task.sleep(for: Self.rest) }
            guard !Task.isCancelled else { return }
            isFirst = false
            pause = nil
            for (cell, task) in running where !cellsInSight.contains(cell) { task.cancel() }
            forgetFarCells()
            loadCells()
            loadOverview()
        }
    }

    /// Nothing is asked then, also when the map moves with a guidance.
    var isAsleep = false {
        didSet { if !isAsleep { askAgain(onlyTemporary: true) } }
    }

    /// Asks what failed: by itself only what can be better now, for the traveller all of it.
    func askAgain(onlyTemporary: Bool) {
        failures = failures.filter { onlyTemporary && !$0.value.isTemporary }
        if let overviewFailure, overviewFailure.isTemporary || !onlyTemporary {
            self.overviewFailure = nil
            asked = nil
        }
        loadCells()
        loadOverview()
        onNewState?()
    }

    /// The map is gone: nobody waits for an answer.
    func stop() {
        cellsInSight = []
        for task in [network, pause, retry, asked?.task] + Array(running.values) { task?.cancel() }
    }

    // MARK: Cells

    private func loadCells() {
        guard pause == nil, !isAsleep else { return }
        for cell in cellsInSight where running.count < Self.atOnce {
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
        guard index.cells.count > Self.cellsInMemory, let middle = cellsInSight.first else { return }
        func distance(_ cell: Cell) -> Int { max(abs(cell.x - middle.x), abs(cell.y - middle.y)) }
        for cell in index.cells.keys.sorted(by: { distance($0) < distance($1) }).dropFirst(Self.cellsInMemory / 2) {
            index.cells[cell] = nil
            fresh.remove(cell)
        }
    }

    // MARK: Overview

    private var isFar: Bool { zoom < MapZoom.allPlaces }

    private var hasOverview: Bool { index.overview.map { isGood($0.area) } ?? false }

    /// Until the map leaves the area, or comes so close that there is more to tell.
    private func isGood(_ area: OverviewArea) -> Bool {
        area.rect.contains(visible) && area.isEnough(at: zoom)
    }

    private func loadOverview() {
        guard pause == nil, !isAsleep, !visible.isNull else { return }
        let isNeeded = isFar && !hasOverview
        // A small move does not start again a request that is on its way.
        if isNeeded, let asked, isGood(asked.area) { return }
        asked?.task.cancel()
        asked = nil
        overviewFailure = nil
        guard isNeeded else { return }
        let area = OverviewArea(rect: visible.grown(by: 0.5).intersection(.world), zoom: zoom)
        let task = Task {
            do {
                let places = try await backend.places(in: Area(area.rect), limit: Self.overviewCount)
                try Task.checkCancellation()
                await show(places) { $0.overview = ($1, area) }
            } catch let error as BackendError where !Task.isCancelled {
                overviewFailure = error
                failed()
                await showSavedCells()
            } catch {}  // cancelled: a newer one is on its way, or nobody needs it
        }
        asked = (area, task)
        onNewState?()
    }

    /// Without an overview the cells that are on the phone have something to show. Not from too far away, where there
    /// would be thousands to look for.
    private func showSavedCells() async {
        guard zoom > 7 else { return }
        var found: [Cell: PlaceGrid] = [:]
        for cell in Cell.covering(visible) where index.cells[cell] == nil {
            guard let saved = await store.saved(cell) else { continue }
            found[cell] = await PlaceGrid.make(saved.places)
            if saved.isFresh { fresh.insert(cell) }
        }
        guard !found.isEmpty else { return }
        index.cells.merge(found) { loaded, _ in loaded }
        onNewPlaces?()
    }

    // MARK: Both

    private func show(_ places: [Place], update: (inout PlaceIndex, PlaceGrid) -> Void) async {
        let signposter = MapSignposts.signposter
        let interval = signposter.beginInterval("Answer to dots", id: signposter.makeSignpostID(), "\(places.count) places")
        let grid = await PlaceGrid.make(places)
        update(&index, grid)
        onNewPlaces?()
        signposter.endInterval("Answer to dots", interval)
    }

    private func failed() {
        onNewState?()
        guard retry == nil else { return }
        retry = Task {
            try? await Task.sleep(for: Self.retryAfter)
            guard !Task.isCancelled else { return }
            retry = nil
            askAgain(onlyTemporary: true)
        }
    }
}
