import Backend
import Domain
import Foundation
import Observation

/// What leaves near the traveller, in an area of the map, or from the favourites. It lives as long as the server is the same.
@Observable
final class HomeModel {
    /// What is asked. A new value asks at once.
    struct Query: Hashable {
        /// `nil`: the position is on its way.
        var subject: HomePlaces.Subject?
        var count = 8
        var attempt = 0
    }

    /// The map area that the traveller chose instead of their position.
    private(set) var area: Area?
    private(set) var places: HomePlaces?
    /// Of `places`.
    private(set) var content: HomeContent?
    private(set) var failure: BackendError?
    /// For the minutes left. Only the rows read it: it changes more often than the rest of the page.
    private(set) var now = Date.now
    var scroll = ScrollMemory<HomeContent.RowID>()
    let search: SearchModel
    let feedNames: FeedNames

    private var count = 8
    private var attempt = 0
    /// The position does not come: the home is useful without it, or with the last one.
    private var isPositionLate = false

    private let backend: BackendClient
    private let store: PlaceStore
    private let location: LocationService
    private let saved: SavedPlacesModel
    /// It goes away with the places when another server is chosen.
    private let lastFavorites = AppServices.placesFolder.appending(path: "favorites.json")
    @ObservationIgnored private var known: KnownDepartures?
    /// Where the traveller was at the last question.
    @ObservationIgnored private var askedFrom: LocationService.Position?
    @ObservationIgnored private var askedAt = Date.distantPast
    /// Counts the contents that were asked: only the last one is shown.
    @ObservationIgnored private var lastContent = 0

    init(services: AppServices) {
        backend = services.backend
        store = services.places
        location = services.location
        saved = services.saved
        feedNames = services.feedNames
        search = SearchModel(services: services)
    }

    var query: Query { Query(subject: subject, count: count, attempt: attempt) }

    private var subject: HomePlaces.Subject? {
        if let area { return .area(area) }
        if location.permission.isGranted {
            if location.position != nil { return .around }
            if !isPositionLate { return nil }
        }
        return .favorites(saved.places.favorites)
    }

    /// Another list was asked, and nothing of it is here yet.
    var isBeginning: Bool {
        switch subject {
        case nil: true
        // They are on the phone.
        case .favorites: false
        case let subject: subject != places?.subject
        }
    }

    /// More places were asked and are not here yet.
    var isMoreComing: Bool { places.map { $0.hasMore && $0.items.count < count } ?? false }

    /// Whether the departures of a place are on their way.
    func isLoading(_ group: HomeContent.Group) -> Bool {
        group.rows.isEmpty && !group.item.isGone && content?.isRecent == false && failure == nil
    }

    /// Whether a position is allowed and on its way.
    var isWaitingForPosition: Bool {
        location.permission.isGranted && (location.position == nil || location.isPositionOld)
    }

    /// Whether it does not come.
    var isWithoutPosition: Bool { isPositionLate && isWaitingForPosition && location.position == nil }

    /// Whether the places are those of where the traveller was before.
    var isOfBefore: Bool { isPositionLate && isWaitingForPosition && subject == .around }

    // MARK: What the traveller asks

    func retry() {
        attempt += 1
    }

    func showMore() {
        count += 8
    }

    /// `nil`: near the traveller again.
    func list(_ area: Area?) {
        guard area != self.area else { return }
        self.area = area
        count = 8
        scroll = ScrollMemory()
    }

    /// Whether the area of the map is another one than that of the list, and not too large to have a list of its own.
    func canList(_ area: Area) -> Bool {
        guard area.diagonal < 15_000 else { return false }
        if case .favorites = subject { return true }
        return places?.center.map { !area.contains($0) } ?? false
    }

    // MARK: Refresh

    /// To be called with each new position. A walk moves the list at its next refresh, a jump at once.
    func travellerMoved() {
        guard subject == .around, let position = location.position, let last = askedFrom else { return }
        // A walk with the phone in a pocket: the nearest stop is another one, and nobody has read the list yet.
        let wasOld = askedAt.timeIntervalSince(last.measuredAt) > 30
        guard position.coordinate.distance(to: last.coordinate) > (wasOld ? max(50, position.accuracy) : 250),
            // The first position is often rough, and the next one good. Else a train would ask all the time.
            wasOld || position.accuracy < last.accuracy / 2 || askedAt.timeIntervalSinceNow < -10
        else { return }
        attempt += 1
    }

    /// To be called for each value of `isWaitingForPosition`.
    func waitForPosition() async {
        guard isWaitingForPosition else { return isPositionLate = false }
        // With a list of before on the screen it is said sooner.
        try? await Task.sleep(for: .seconds(location.position == nil ? 8 : 1))
        if !Task.isCancelled { isPositionLate = true }
    }

    func refresh() async -> Duration? {
        guard let subject else { return nil }
        askedAt = .now
        let isOfFavorites = if case .favorites = subject { true } else { false }
        var found: HomePlaces?
        do {
            if isOfFavorites {
                let isOther = subject != places?.subject
                begin(try await find(subject))
                if isOther, let last = await LastFavorites.read(from: lastFavorites), last.places.subject == subject {
                    try Task.checkCancellation()
                    (places, known) = (last.places, last.known)
                    await show()
                }
                try await saved.findStops(with: backend)
            }
            let new = try await find(subject)
            try Task.checkCancellation()
            begin(new)
            found = new
            if !new.items.isEmpty {
                let question = PlaceModel.Query(perLine: 3)
                let stops = new.items.flatMap { $0.place.stops.map(\.id) }
                let board = try await backend.departures(
                    from: stops, start: nil, window: question.window, perLine: question.perLine)
                known = await KnownDepartures.after(known, board, query: question)
                try Task.checkCancellation()
            }
            places = new
            await show()
            failure = nil
            if content?.gaps.isEmpty == false { await feedNames.load() }
            if !isOfFavorites {
                try? await saved.findStops(with: backend)
            } else if let known {
                await LastFavorites(places: new, known: known).write(to: lastFavorites)
            }
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
            if var found {
                // The traveller can have walked, and the phone still knows which stops are near.
                let answered = Set((places?.items ?? []).filter(\.isAnswered).map(\.place.id))
                for index in found.items.indices where !answered.contains(found.items[index].place.id) {
                    found.items[index].isAnswered = false
                }
                places = found
                await show()
            }
        }
        return Refresh.pause(after: failure)
    }

    /// Another list than before, or one far from it: the names of its places come at once, the departures in a moment.
    private func begin(_ new: HomePlaces) {
        let old = Set((places?.items ?? []).map(\.place.id))
        guard
            known == nil || new.subject != places?.subject
                || !new.items.isEmpty && !new.items.contains(where: { old.contains($0.place.id) })
        else { return }
        known = nil
        lastContent += 1
        (places, content) = (new, HomeContent(new))
    }

    /// Minutes go by also without an answer.
    func tick() async -> Duration {
        await show()
        return .seconds(5)
    }

    private func show() async {
        guard let known, let places else { return }
        lastContent += 1
        let number = lastContent
        let now = Date.now
        let new = await HomeContent.made(of: places, known, now: now, unless: content)
        guard number == lastContent else { return }
        self.now = now
        if let new { content = new }
    }

    private func find(_ subject: HomePlaces.Subject) async throws -> HomePlaces {
        var found = HomePlaces(subject: subject)
        var nearest: [Place] = []
        switch subject {
        case .around:
            guard let position = location.position else { throw CancellationError() }
            let point = position.coordinate
            askedFrom = position
            found.center = point
            (nearest, found.isWhole) = try await store.places(in: Area(around: point, reach: 1000))
            if nearest.isEmpty {
                (nearest, found.isWhole) = try await store.places(in: Area(around: point, reach: 5000))
                nearest = Array(nearest.prefix(3))
                found.isFar = true
            }
        case .area(let area):
            found.center = area.center
            (nearest, found.isWhole) = try await store.places(in: area)
        case .favorites(let stops):
            found.items = stops.map { stop in
                HomePlaces.Item(place: saved.found[stop.id] ?? Place(stop), isGone: saved.gone.contains(stop.id))
            }
            return found
        }
        found.hasMore = nearest.count > count
        found.items = nearest.prefix(count).map { HomePlaces.Item(place: $0) }
        return found
    }
}

/// The last answer about the favourites, for the next launch. Only a cache: when it cannot be read there is none.
private nonisolated struct LastFavorites: Codable {
    var places: HomePlaces
    var known: KnownDepartures

    @concurrent
    static func read(from file: URL) async -> LastFavorites? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(LastFavorites.self, from: $0) }
    }

    @concurrent
    func write(to file: URL) async {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
}

nonisolated extension Place {
    /// Until the backend says which place has the stop now.
    init(_ stop: SavedStop) {
        self.init(
            name: stop.name, locality: stop.locality, coordinate: stop.coordinate, modes: stop.modes,
            stops: [Stop(stop)], lineCount: 0)
    }
}
