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

        var title: String {
            switch self {
            case .positionNotFound: String(localized: "Non trovo la tua posizione")
            case .sameEnds: String(localized: "Partenza e arrivo sono quasi lo stesso punto")
            case .failed(.outsideCoverage(.origin?)): String(localized: "La partenza è fuori dalla zona coperta")
            case .failed(.outsideCoverage(.destination?)): String(localized: "L'arrivo è fuori dalla zona coperta")
            case .failed(let failure): failure.title
            }
        }
    }

    /// What the list has on one of its sides.
    enum More: Hashable {
        case offered, loading
        case failed(BackendError)
        /// Nothing for twelve hours.
        case ended
    }

    enum Sheet: Hashable, Identifiable {
        case departure, arrival, stay, options

        var id: Self { self }
    }

    let route: Route
    /// Asked for the present options, or `nil`.
    private(set) var plan: JourneyPlan?
    private(set) var roundTrips: RoundTripPlan?
    var receivedAt: Date? { roundTrips?.receivedAt ?? plan?.receivedAt }
    var journeys: [Journey] { roundTrips?.groups.map(\.outbound) ?? plan?.journeys ?? [] }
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
    /// It was not found again for that search.
    private(set) var isPositionOld = false
    /// The one that the traveller has opened last, as its page has left it.
    private(set) var opened: Journey.ID?
    let scroll = ScrollMemory<Journey.ID>()

    /// Over the page. Here and not in the view, because turning the phone makes the view again.
    var sheet: Sheet?
    /// The views of the page, the newest one last: turning the phone makes one before it takes the old one away.
    @ObservationIgnored var views: [UUID] = []
    /// The time on the wheels, not chosen yet.
    var draft = Date.now
    var draftStay: TimeInterval = 0

    func editStay() {
        draftStay = Double(route.minimumStay ?? 150) * 60
        sheet = .stay
    }

    var oneWay: Route {
        var route = route
        route.minimumStay = nil
        return route
    }

    let preferences: Preferences
    let location: LocationService
    let feedNames: FeedNames
    let saved: SavedPlacesModel
    private let backend: BackendClient
    /// Those of `plan` and of the search that is running. They can be changed on a page above this one too.
    private var options: JourneyOptions
    private var attempt = 0
    /// The search that `plan` answers. Without a plan, the next one after a search that has found nothing.
    @ObservationIgnored private(set) var request: JourneyRequest?
    /// The sides that `plan` has been made longer on, in this order.
    @ObservationIgnored private var added: [JourneyPlan.Side] = []
    /// The question that needs no other search: it has an answer, or can have none.
    private var settled: Query?
    /// The question that got a failure, or no position. It is asked again by itself, and nobody waits for that.
    private var failed: Query?

    init(route: Route, services: AppServices) {
        self.route = route
        time = route.time
        backend = services.backend
        location = services.location
        feedNames = services.feedNames
        preferences = services.preferences
        saved = services.saved
        options = services.preferences.options
    }

    // MARK: Search

    var query: Query {
        let usesPosition = route.origin == .ownPosition || route.destination == .ownPosition
        // What is changed in the open sheet is one search, when it closes.
        let options = sheet == .options ? options : wanted
        return Query(options: options, isPositionAllowed: !usesPosition || location.permission.isGranted, attempt: attempt)
    }

    /// The options of the traveller, without what the server cannot do, and with where their own vehicle is.
    var wanted: JourneyOptions {
        var options = feedNames.possible(preferences.options)
        if route.isWithoutVehicle == true { options.own = nil }
        // That the bicycle is at the station says nothing of the car.
        if let parked = parked(at: now), parked.mode == options.own?.mode {
            options.own = isFetching(parked) ? options.own?.left(at: parked) : nil
        }
        return options
    }

    /// Whether the journeys go by way of the vehicle. The server lists such ways also when they take longer: who goes to
    /// lunch with the car at the edge of the town would find it in half of the list.
    private func isFetching(_ parked: ParkedVehicle) -> Bool {
        guard route.minimumStay == nil else { return false }
        if let isWithoutVehicle = route.isWithoutVehicle { return !isWithoutVehicle }
        guard case .chosen(let end) = route.destination else { return false }
        return parked.isOnTheWay(to: end.coordinate, home: saved.places.home?.coordinate)
    }

    /// The vehicle that stands somewhere at the time of the search, as far as the app knows.
    func parked(at now: Date) -> ParkedVehicle? { saved.places.parked(at: time == .now ? now : time.date) }

    /// The own vehicle that the traveller does not have with them, and where it is: also when the search is not to use it, or
    /// the server does not know it. `canBeFetched`: the journeys leave it there, and could go by way of it.
    var awayVehicle: (mode: Mode, text: String, canBeFetched: Bool)? {
        let own = feedNames.possible(preferences.options).own
        let parked = parked(at: now)
        if let own, own.mode != parked?.mode, route.isWithoutVehicle == true {
            return (own.mode, String(localized: "\(own.mode.ownName.asSentence) non è con te"), false)
        }
        return parked.map { parked in
            let canFetch = own?.mode == parked.mode && own?.left(at: parked) != nil
            var text = parked.text(at: now)
            if canFetch, route.minimumStay != nil {
                text += " " + String(localized: "Per l'andata e il ritorno cerco senza \(parked.mode.ownName).")
            }
            return (parked.mode, text, canFetch && route.minimumStay == nil && !isFetching(parked))
        }
    }

    /// The vehicle that the journeys were to fetch, and none of those in the list does.
    var vehicleLeftBehind: Mode? {
        guard let parked = request?.options.own?.parked, plan?.journeys.allSatisfy({ $0.use == nil }) == true else { return nil }
        return parked.mode
    }

    /// `awayVehicle` is with the traveller again. Another one stays where it is.
    func takeBack() {
        if saved.places.parked?.mode == awayVehicle?.mode { saved.change { $0.parked = nil } }
    }

    /// The traveller waits for an answer.
    var isSearching: Bool { query.isPositionAllowed && query != settled && query != failed }

    /// Too old to choose from. A failure says so in its own way.
    var isOld: Bool { problem == nil && isOverLimit }

    /// The updates fail, and the times are not live any more: the lines lose their tints.
    var isFailedAndOld: Bool { problem != nil && isOverLimit }

    private var isOverLimit: Bool { receivedAt.map { now.timeIntervalSince($0) > Refresh.liveLimit } ?? false }

    func search() async -> Duration? {
        // The rows of its options, and the names of who has no timetable, must not push away what is there already.
        let coverage = Task { await feedNames.load() }
        // Whether the server knows an own vehicle at all.
        if preferences.options.own != nil { await coverage.value }
        let query = query
        if query.options != options {
            options = query.options
            forget()
        }
        guard query != settled, query.isPositionAllowed, let origin = route.origin, let destination = route.destination else {
            return nil
        }
        do {
            let (start, end) = (await coordinate(of: origin), await coordinate(of: destination))
            try check(query)
            guard let start, let end else {
                // It goes on looking: who comes out of a station is found again.
                fail(.positionNotFound, query)
                return .seconds(5)
            }
            guard start.distance(to: end) > 50 else {
                // There is nothing to ask. An older list was for a traveller who was somewhere else.
                forget()
                fail(.sameEnds, query)
                settled = query
                return nil
            }
            if time.hasPassed(at: .now) { time = .now }
            // An update asks again what has found the list.
            var request = request ?? JourneyRequest(origin: start, destination: end, time: time, options: options)
            (request.origin, request.destination) = (start, end)
            (request.originPlace, request.destinationPlace) = (origin.place, destination.place)
            if request.time.hasPassed(at: .now) { request.time = time }
            if let minimum = route.minimumStay {
                let answer = try await backend.roundTrips(request, minimumMinutes: minimum)
                try check(query)
                let isKnown = isOld && roundTrips?.groups.isEmpty == true && answer.groups.isEmpty
                (problem, settled, roundTrips, self.request, now) = (nil, query, answer, request, .now)
                if shown.flatMap(journey) == nil { shown = journeys.first?.id }
                if !isKnown { sayAnswer() }
                return nil
            }
            // Nobody goes on reading what has left.
            if isTooLate { added = [] }
            let plan = try await list(for: request)
            try check(query)
            // There is still nothing, and it was `tick` that has asked.
            let isKnown = isOld && self.plan?.journeys.isEmpty == true && plan.journeys.isEmpty
            (problem, settled) = (nil, query)
            // What the traveller waits for goes on, from the new list.
            if earlier != .loading { earlier = .offered }
            if later != .loading { later = .offered }
            show(plan, for: request)
            if !isKnown { sayAnswer() }
            if shown.flatMap(journey) == nil { shown = remaining.shownFirst(for: wish(of: request))?.id }
        } catch is CancellationError {
            return nil
        } catch {
            guard query == self.query else { return nil }
            let failure = error as? BackendError ?? .broken("\(error)")
            fail(.failed(failure), query)
            let pause = Refresh.pause(after: failure)
            if pause == nil { settled = query }
            return pause
        }
        return nil
    }

    /// The first time VoiceOver says it, not at each new try.
    private func fail(_ problem: Problem, _ query: Query) {
        if failed != query { VoiceOver.say(problem.title) }
        // Nobody knows any more that there is nothing.
        if plan?.journeys.isEmpty == true { plan = nil }
        if roundTrips?.groups.isEmpty == true { roundTrips = nil }
        (self.problem, failed) = (problem, query)
    }

    /// Who does not see the list does not know that it is there: the focus is on the ends of the journey.
    private func sayAnswer() {
        if let roundTrips {
            if let first = roundTrips.groups.first, let back = first.visit.choices.first {
                let start = first.outbound.departure.moment(from: now, isSpoken: true)
                let end = back.departure.moment(from: now, isSpoken: true)
                VoiceOver.say(String(localized: "Andata e ritorno. Parti \(start), riparti \(end)."))
            } else {
                VoiceOver.say(emptyTitle(roundTrips))
            }
            return
        }
        guard let plan else { return }
        let journeys = remaining.journeys
        // As the page: over the list that its rides have left, with a button, and in it the walk that can still be made.
        let tooLate = isTooLate ? "\(Self.tooLate). " : ""
        guard let first = journeys.first else {
            return VoiceOver.say(isTooLate ? tooLate + wayOut : feedNames.nothing(in: plan))
        }
        let moment = first.departure.moment(from: now, isSpoken: true)
        VoiceOver.say(tooLate + String(localized: "\(journeys.count) viaggi, il primo parte \(moment)"))
    }

    func emptyTitle(_ trips: RoundTripPlan) -> String {
        if trips.isIncomplete { return String(localized: "Non ho potuto verificare tutti i ritorni") }
        if !trips.silentFeeds.isEmpty { return feedNames.silence(of: trips.silentFeeds) }
        if !trips.expiredFeeds.isEmpty { return feedNames.absence(of: trips.expiredFeeds) }
        return trips.outboundFound
            ? String(localized: "Nessun ritorno compatibile") : String(localized: "Nessuna andata trovata")
    }

    /// As long as the traveller had made it, so that an update takes away nothing that they read.
    private func list(for request: JourneyRequest) async throws -> JourneyPlan {
        var plan = try await backend.journeys(request)
        var index = 0
        // One more can come while this waits.
        while index < added.count {
            if let next = plan.request(for: added[index], of: request) {
                plan = plan.adding(try await more(for: next), on: added[index])
            }
            index += 1
        }
        return plan
    }

    /// What goes on a list. Nothing after the last day of the timetables, or before the first one.
    private func more(for request: JourneyRequest) async throws -> JourneyPlan {
        do { return try await backend.journeys(request) } catch BackendError.dateOutOfRange {
            return JourneyPlan(journeys: [], silentFeeds: [], expiredFeeds: [], receivedAt: .now)
        }
    }

    /// After each wait: nobody may want the answer any more. The options can change before the task is cancelled.
    private func check(_ query: Query) throws {
        try Task.checkCancellation()
        if query != self.query { throw CancellationError() }
    }

    /// After a tap, so the page shows that it searches. An old list stays until the new one is here.
    func searchAgain() {
        // A tap more would only start it again.
        guard !isSearching else { return }
        if receivedAt == nil { problem = nil }
        attempt += 1
    }

    /// Nothing was found: the same search where it has not looked yet.
    func lookFurther(on side: JourneyPlan.Side) {
        guard let plan, let request, let next = plan.request(for: side, of: request) else { return }
        forget()
        self.request = next
        attempt += 1
    }

    /// An answer for other options is not an answer. Who takes the old ones back asks again.
    private func forget() {
        roundTrips = nil
        (plan, request, problem, shown, settled, failed) = (nil, nil, nil, nil, nil, nil)
        (added, earlier, later) = ([], .offered, .offered)
    }

    private func coordinate(of end: Route.End) async -> Coordinate? {
        guard case .chosen(let end) = end else {
            // Underground an update goes on with the one that found the list, whatever its age: the page says it.
            position = await location.current() ?? position
            isPositionOld = position.map { $0.measuredAt.timeIntervalSinceNow < -60 } ?? false
            return position?.coordinate
        }
        return end.coordinate
    }

    // MARK: The list

    /// Too late to start. Who only walks, or takes a shared or an own vehicle, leaves when they want.
    func hasLeft(_ journey: Journey) -> Bool {
        // A minute more, as for a departure: some people run.
        journey.isTimed && journey.departure.instant <= now.addingTimeInterval(-60)
    }

    /// No vehicle of the list can be caught any more. Who only walks can still leave.
    var isTooLate: Bool {
        let timed = journeys.filter(\.isTimed)
        return !timed.isEmpty && timed.allSatisfy(hasLeft)
    }

    static let tooLate = String(localized: "Ormai è tardi per queste corse")
    /// The button for who is too late.
    var wayOut: String { time == .now ? String(localized: "Aggiorna") : String(localized: "Parti ora") }

    /// The feeds at the ends that have a timetable today, and none for the day of the search. Nobody sees in a list that the
    /// metro is missing: trains take its place.
    var ended: [String] {
        guard let plan, let request else { return [] }
        return feedNames.current(of: plan.expiredFeeds, near: [request.origin, request.destination])
    }

    /// The search on the nearest day with timetables of all those.
    var timeBeforeEnd: JourneyRequest.Time? { feedNames.days(of: ended).flatMap { request?.time.moved(into: $0) } }

    /// There are only walks, as far as people take a bus. It can be so at night, or because timetables are missing without a
    /// word of the server: some have hardly a run in their last days.
    var hasOnlyLongWalks: Bool {
        guard let plan, let request, !plan.journeys.contains(where: \.isTimed) else { return false }
        return request.origin.distance(to: request.destination) > 1000
    }

    func tick() -> Duration {
        now = .now
        // Who walks leaves when they want: now. In the same place, because an order that changes by itself moves the rows.
        for (index, journey) in (plan?.journeys ?? []).enumerated() {
            if let moved = journey.moved(to: now) { plan?.journeys[index] = moved }
        }
        for (index, group) in (roundTrips?.groups ?? []).enumerated() {
            if !group.visit.hasArrived, let moved = group.outbound.moved(to: now, exact: true), let arrival = moved.arrival {
                roundTrips?.groups[index].outbound = moved
                roundTrips?.groups[index].visit.arrival = arrival
            }
        }
        updateLabels()
        // That there is nothing is true for as long as a live time is. Old journeys can still be read.
        if isOld, journeys.isEmpty { searchAgain() }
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

    /// With the time of the traveller: a search that has found nothing goes on from another one.
    private func wish(of request: JourneyRequest) -> JourneyRequest {
        var wish = request
        wish.time = time
        return wish
    }

    /// A journey that has left is not the fastest any more.
    private func updateLabels() {
        guard let request else { return }
        let new = remaining.labels(for: wish(of: request))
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
        do {
            while more(on: side) == .loading {
                guard let request, let next = plan?.request(for: side, of: request) else { return set(.offered, on: side) }
                let answer = try await more(for: next)
                try Task.checkCancellation()
                // After an update in the meantime the list can end somewhere else.
                guard let plan, self.request == request, plan.request(for: side, of: request) == next else { continue }
                let longer = plan.adding(answer, on: side)
                let isLonger =
                    side == .earlier
                    ? longer.journeys.first?.id != plan.journeys.first?.id : longer.journeys.last?.id != plan.journeys.last?.id
                // It can have moved on without a new row on this side: then it goes on by itself.
                let isEnded = !isLonger && longer.request(for: side, of: request) == next
                if !isEnded { added.append(side) }
                // The list stays at its top when nothing comes over its first row.
                if let first = plan.journeys.first?.id, longer.journeys.first?.id != first { scroll.addsRows(above: first) }
                if isLonger { set(.offered, on: side) } else if isEnded { set(.ended, on: side) }
                show(longer, for: request)
            }
        } catch is CancellationError {
        } catch {
            set(.failed(error as? BackendError ?? .broken("\(error)")), on: side)
        }
    }

    // MARK: The open journey

    private func journey(_ id: Journey.ID) -> Journey? { journeys.first { $0.id == id } }

    /// Puts what the page of a journey knows better in the place of the one with `id`: with new times, or with another
    /// departure, which makes it another journey with another id. Without a list, as after a relaunch, only its id is
    /// of use: the search that comes is newer.
    func replace(_ id: Journey.ID, with journey: Journey, visit: Visit? = nil) {
        opened = journey.id
        if let visit, let index = roundTrips?.groups.firstIndex(where: { $0.visit.id == visit.id }) {
            roundTrips?.groups[index].outbound = journey
            roundTrips?.groups[index].visit = visit
            if shown == id { shown = journey.id }
            return
        }
        guard var plan, let request, plan.journeys.contains(where: { $0.id == id }) else { return }
        plan.replace(id, with: journey)
        if shown == id { shown = journey.id }
        show(plan, for: request)
    }

    /// Shows on the map the journey that the traveller has touched or opened.
    func showOnMap(_ id: Journey.ID) {
        if journey(id) != nil { (shown, opened) = (id, id) }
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

nonisolated extension Leg {
    /// Where the own vehicle is left, or was. `nil` where no parking place is known: its sign would promise one.
    fileprivate var parking: Coordinate? {
        let place = [from, to].first(where: \.isVehiclePlace)
        if case .parking(let parking) = place?.kind, parking.kind == .noneKnown { return nil }
        return place?.coordinate
    }
}

nonisolated extension Journey {
    fileprivate var isTimed: Bool { legs.contains { $0.ride != nil } }

    var mapPaths: [MapPath] {
        legs.enumerated().map { index, leg in
            let ends = [leg.from.coordinate, leg.to.coordinate]
            let points = leg.isNoWalk ? [] : leg.path.isEmpty ? ends : leg.path
            return switch leg.kind {
            case .walk: MapPath(id: index, points: points, style: .walk)
            case .ride(let ride): MapPath(id: index, points: points, style: .ride(ride.line.color), stops: ends)
            case .shared: MapPath(id: index, points: points, style: .ride(nil), stops: ends)
            case .own: MapPath(id: index, points: points, style: .own, parking: leg.parking)
            }
        }
    }
}
