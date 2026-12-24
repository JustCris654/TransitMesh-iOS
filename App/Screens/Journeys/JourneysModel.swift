import Backend
import Domain
import Foundation
import Observation

/// The journeys of one route: found, continued on both sides, and kept in line with the one that is open.
@Observable
final class JourneysModel {
    /// What makes another search when it changes. The ends and the time are those of the page.
    struct Query: Hashable {
        var options: JourneyOptions
        var isPositionAllowed: Bool
        var attempt = 0
    }

    /// Why there is no list, or no newer one.
    enum Problem: Hashable {
        case positionNotFound
        /// There is nowhere to go.
        case sameEnds
        case failed(BackendError)
    }

    /// What the list has on one of its sides.
    enum More: Hashable {
        case offered, loading
        case failed(BackendError)
        /// Nothing for twelve hours.
        case ended
    }

    enum Sheet: Hashable, Identifiable {
        case departure, arrival, options

        var id: Self { self }
    }

    let route: Route
    /// Asked for the present options, or `nil`.
    private(set) var plan: JourneyPlan?
    private(set) var problem: Problem?
    private(set) var earlier = More.offered
    private(set) var later = More.offered
    private(set) var labels: [Journey.ID: Journey.Label] = [:]
    /// On the map.
    private(set) var shown: Journey.ID?
    /// For what has left, and for the age of the live times.
    private(set) var now = Date.now
    /// The one of `route` until it goes by: then it is now.
    private(set) var time: JourneyRequest.Time
    /// The one at the last search, when it was asked for.
    private(set) var position: LocationService.Position?
    var scroll = ScrollMemory<Journey.ID>()

    /// Over the page. Here and not in the view, because turning the phone makes the view again.
    var sheet: Sheet? {
        // Not when the sheet has gone: turning the phone on its side takes it away without a word to the page.
        didSet { if sheet == nil { takeOptions() } }
    }
    /// The time on the wheels, not chosen yet.
    var draft = Date.now

    let preferences: Preferences
    let location: LocationService
    let feedNames: FeedNames
    private let backend: BackendClient
    private var options: JourneyOptions
    private var attempt = 0
    /// The search that `plan` answers.
    @ObservationIgnored private(set) var request: JourneyRequest?
    /// The question that needs no other search: it has an answer, or can have none.
    private var settled: Query?

    init(route: Route, services: AppServices) {
        self.route = route
        time = route.time
        backend = services.backend
        location = services.location
        feedNames = services.feedNames
        preferences = services.preferences
        options = services.preferences.options
    }

    // MARK: Search

    var query: Query {
        let usesPosition = route.origin == .ownPosition || route.destination == .ownPosition
        return Query(options: options, isPositionAllowed: !usesPosition || location.permission.isGranted, attempt: attempt)
    }

    var isSearching: Bool { settled != query }

    /// Too old to choose from. A failure says so in its own way.
    var isOld: Bool {
        guard let plan, problem == nil else { return false }
        return now.timeIntervalSince(plan.receivedAt) > Refresh.liveLimit
    }

    func search() async -> Duration? {
        let query = query
        guard query != settled, query.isPositionAllowed, let origin = route.origin, let destination = route.destination else {
            return nil
        }
        do {
            guard let start = await coordinate(of: origin), let end = await coordinate(of: destination) else {
                try Task.checkCancellation()
                return give(up: .positionNotFound, on: query)
            }
            guard start.distance(to: end) > 50 else {
                return give(up: .sameEnds, on: query)
            }
            if time.hasPassed(at: .now) { time = .now }
            let request = JourneyRequest(origin: start, destination: end, time: time, options: options)
            let plan = try await backend.journeys(request)
            try Task.checkCancellation()
            // The options can change before this task is cancelled.
            guard query == self.query else { return nil }
            (problem, settled) = (nil, query)
            (earlier, later) = (.offered, .offered)
            show(plan, for: request)
            if shown.flatMap(journey) == nil { shown = remaining.shownFirst(for: request)?.id }
        } catch is CancellationError {
            return nil
        } catch {
            let failure = error as? BackendError ?? .broken("\(error)")
            problem = .failed(failure)
            let pause = Refresh.pause(after: failure)
            if pause == nil { settled = query }
            return pause
        }
        return nil
    }

    /// There is nothing to ask. An older list was for a traveller who was somewhere else.
    private func give(up problem: Problem, on query: Query) -> Duration? {
        forget()
        (self.problem, settled) = (problem, query)
        return nil
    }

    /// After a tap, so the page shows that it searches. An old list stays until the new one is here.
    func searchAgain() {
        if plan == nil { problem = nil }
        attempt += 1
    }

    /// What was changed while the options were open is one search.
    private func takeOptions() {
        guard options != preferences.options else { return }
        options = preferences.options
        forget()
    }

    func change(_ change: (inout JourneyOptions) -> Void) {
        change(&preferences.options)
        takeOptions()
    }

    /// An answer for other options is not an answer. Who takes the old ones back asks again.
    private func forget() {
        (plan, request, problem, shown, settled) = (nil, nil, nil, nil, nil)
    }

    private func coordinate(of end: Route.End) async -> Coordinate? {
        guard case .chosen(let end) = end else {
            // In a tunnel the last one is better than no list.
            position = await location.current() ?? position
            return position?.coordinate
        }
        return end.coordinate
    }

    // MARK: The list

    /// Too late to start. Who only walks, or takes a shared vehicle, leaves when they want.
    func hasLeft(_ journey: Journey) -> Bool {
        // A minute more, as for a departure: some people run.
        journey.departure.instant <= now.addingTimeInterval(-60) && journey.legs.contains { $0.ride != nil }
    }

    func tick() -> Duration {
        now = .now
        updateLabels()
        return .seconds(5)
    }

    /// Those that can still be taken.
    private var remaining: JourneyPlan {
        var plan = plan ?? JourneyPlan(journeys: [], silentFeeds: [], expiredFeeds: [], receivedAt: now)
        plan.journeys.removeAll(where: hasLeft)
        return plan
    }

    private func show(_ plan: JourneyPlan, for request: JourneyRequest) {
        (self.plan, self.request, now) = (plan, request, .now)
        updateLabels()
        if !plan.silentFeeds.isEmpty || !plan.expiredFeeds.isEmpty { Task { await feedNames.load() } }
    }

    /// A journey that has left is not the fastest any more.
    private func updateLabels() {
        guard let request else { return }
        let new = remaining.labels(for: request)
        if new != labels { labels = new }
    }

    // MARK: Before and after

    func more(on side: JourneyPlan.Side) -> More { side == .earlier ? earlier : later }

    private func set(_ more: More, on side: JourneyPlan.Side) {
        if side == .earlier { earlier = more } else { later = more }
    }

    func offersMore(on side: JourneyPlan.Side) -> Bool {
        guard let plan, let request else { return false }
        return plan.request(for: side, of: request) != nil
    }

    func askMore(on side: JourneyPlan.Side) { set(.loading, on: side) }

    func loadMore(on side: JourneyPlan.Side) async {
        guard more(on: side) == .loading, let request, let next = plan?.request(for: side, of: request) else { return }
        do {
            let answer = try await backend.journeys(next)
            try Task.checkCancellation()
            guard let plan, self.request == request else { return }
            if plan.journeys.isEmpty {
                show(answer, for: next)
                shown = remaining.shownFirst(for: next)?.id
                set(.offered, on: side)
            } else {
                let longer = plan.adding(answer)
                if side == .earlier { scroll.addsRows(above: plan.journeys[0].id) }
                set(longer.journeys.count == plan.journeys.count ? .ended : .offered, on: side)
                show(longer, for: request)
            }
        } catch is CancellationError {
        } catch {
            set(.failed(error as? BackendError ?? .broken("\(error)")), on: side)
        }
    }

    // MARK: The open journey

    /// How a journey of the list stands now.
    func journey(_ id: Journey.ID) -> Journey? { plan?.journeys.first { $0.id == id } }

    /// Puts what the page of a journey knows better in the place of the one with `id`: with new times, or with another
    /// departure, which makes it another journey.
    func replace(_ id: Journey.ID, with journey: Journey) {
        guard let plan, let request, plan.journeys.contains(where: { $0.id == id }) else { return }
        let others = plan.journeys.filter { $0.id != id && $0.id != journey.id }
        if shown == id { shown = journey.id }
        show(
            JourneyPlan(
                journeys: others + [journey], silentFeeds: plan.silentFeeds, expiredFeeds: plan.expiredFeeds,
                receivedAt: plan.receivedAt),
            for: request)
    }

    /// Shows on the map the journey that the traveller has touched or opened.
    func showOnMap(_ id: Journey.ID) {
        if journey(id) != nil { shown = id }
    }

    var paths: [MapPath] { shown.flatMap(journey).map(\.mapPaths) ?? [] }
}

extension JourneyRequest.Time {
    /// Nobody can leave, or arrive, at that time any more.
    fileprivate func hasPassed(at now: Date) -> Bool {
        switch self {
        case .now: false
        case .departure(let date), .arrival(let date): date <= now
        }
    }
}

nonisolated extension Journey {
    var mapPaths: [MapPath] {
        legs.enumerated().map { index, leg in
            let points = leg.path.isEmpty ? [leg.from.coordinate, leg.to.coordinate] : leg.path
            let ends = [leg.from.coordinate, leg.to.coordinate]
            return switch leg.kind {
            case .walk: MapPath(id: index, points: points, style: .walk)
            case .ride(let ride): MapPath(id: index, points: points, style: .ride(ride.line.color), stops: ends)
            case .shared: MapPath(id: index, points: points, style: .ride(nil), stops: ends)
            }
        }
    }
}
