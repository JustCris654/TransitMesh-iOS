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
    /// What is listed, or will be in a moment: `content` is made of it.
    @ObservationIgnored private var places: HomePlaces?
    /// The last answer about each kind of list. Its places can be others by now: it is still all that the phone knows of
    /// those that stay, while the next answer is on its way or does not come.
    @ObservationIgnored private var answers: [HomePlaces.Subject.Kind: HomeAnswer] = [:]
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
        search = SearchModel(goal: .destination, services: services)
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
        case let subject: subject != content?.places.subject
        }
    }

    /// More places were asked and are not here yet.
    var isMoreComing: Bool { content.map { $0.places.hasMore && $0.places.items.count < count } ?? false }

    /// Whether the departures of a place are on their way.
    func isLoading(_ group: HomeContent.Group) -> Bool {
        group.rows.isEmpty && !group.item.isGone && !(group.isAnswered && content?.isRecent == true) && failure == nil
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
        return content?.places.center.map { !area.contains($0) } ?? false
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
        let kind = subject.kind
        var found: HomePlaces?
        do {
            if kind == .favorites {
                if answers[kind] == nil {
                    let last = await HomeAnswer.read(from: lastFavorites)
                    try Task.checkCancellation()
                    answers[kind] = last
                }
                await begin(try await find(subject))
                try await saved.findStops(with: backend)
            }
            let new = try await find(subject)
            try Task.checkCancellation()
            await begin(new)
            try Task.checkCancellation()
            found = new
            if !new.items.isEmpty {
                let question = PlaceModel.Query(perLine: 3)
                let asked = new.items.map(\.place)
                let stops = asked.flatMap { $0.stops.map(\.id) }
                let board = try await backend.departures(
                    from: stops, start: nil, window: question.window, perLine: question.perLine)
                let known = try await KnownDepartures.after(
                    answers[kind]?.known, board, from: stops, query: question, backend: backend)
                try Task.checkCancellation()
                answers[kind] = HomeAnswer(places: asked, known: known)
            }
            places = new
            await show()
            try Task.checkCancellation()
            failure = nil
            if content?.gaps.isEmpty == false { await feedNames.load() }
            if kind == .favorites {
                await answers[kind]?.write(to: lastFavorites)
            } else {
                try? await saved.findStops(with: backend)
            }
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
            if let found {
                // The traveller can have walked, and the phone still knows which stops are near.
                places = found
                await show()
            }
        }
        return Refresh.pause(after: failure)
    }

    /// Another list than before, or one far from it: the names of its places come at once, with the departures that are
    /// already known. The others come in a moment.
    private func begin(_ new: HomePlaces) async {
        let old = Set((places?.items ?? []).map(\.place.id))
        guard
            answers[new.subject.kind] == nil || new.subject != places?.subject
                || !new.items.isEmpty && !new.items.contains(where: { old.contains($0.place.id) })
        else { return }
        places = new
        await show()
    }

    /// Minutes go by also without an answer.
    func tick() async -> Duration {
        await show()
        return .seconds(5)
    }

    private func show() async {
        guard let places else { return }
        lastContent += 1
        let number = lastContent
        let now = Date.now
        let new = await HomeContent.made(of: places, answers[places.subject.kind], now: now, unless: content)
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
            func places(within reach: Double) async throws -> (places: [Place], isWhole: Bool) {
                let found = try await store.places(in: Area(around: point, reach: reach))
                // The corners of the area are farther than its sides, and nearer places are on the other side of those.
                return (found.places.filter { $0.coordinate.distance(to: point) <= reach }, found.isWhole)
            }
            (nearest, found.isWhole) = try await places(within: 1000)
            if nearest.isEmpty {
                (nearest, found.isWhole) = try await places(within: 5000)
                nearest = Array(nearest.prefix(3))
                found.isFar = true
            }
        case .area(let area):
            found.center = area.center
            (nearest, found.isWhole) = try await store.places(in: area)
        case .favorites(let stops):
            // After a launch, until the server says it again: the place of the last answer has all the platforms.
            let last = answers[.favorites]?.places ?? []
            found.items = stops.map { stop in
                let place = saved.found[stop.id] ?? last.first { $0.stops.contains { $0.id == stop.id } } ?? Place(stop)
                return HomePlaces.Item(place: place, isGone: saved.gone.contains(stop.id))
            }
            return found
        }
        found.hasMore = nearest.count > count
        found.items = nearest.prefix(count).map { HomePlaces.Item(place: $0) }
        return found
    }
}

/// Those about the favourites are kept for the next launch. Only a cache: when one cannot be read there is none.
nonisolated extension HomeAnswer {
    @concurrent
    static func read(from file: URL) async -> HomeAnswer? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(HomeAnswer.self, from: $0) }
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
