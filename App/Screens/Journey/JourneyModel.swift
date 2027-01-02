import Backend
import Domain
import Observation
import SwiftUI

/// A journey that is open: how it stands now, and what the traveller changes in it.
///
/// Not a part of the list, which has no journeys after a relaunch, and knows another departure by another id. The list
/// takes a copy of each new form, for who goes back.
@Observable
final class JourneyModel {
    /// What a leg shows only after a tap. By the position of the leg in the journey.
    enum Detail: Hashable {
        case stops(Int), directions(Int), departures(Int)
    }

    /// The rows of the line, and the one over it. The first number is the position of a leg.
    enum Row: Hashable {
        case summary
        /// What can come over the line with an answer: the first row of each.
        case warning(JourneyWarning.Topic), doubt, alerts
        case start
        /// Between two rides without a walk. The number is that of the second one.
        case change(Int)
        case leg(Int)
        /// What else there is to do with a leg. Only where there is something: a row without content is a black line.
        case more(Int)
        case pass(Int, Int), direction(Int, Int, WalkDirection), other(Int, RunID), noOther(Int), allOperators(Int)
        case arrival(Int)
        /// Where the own vehicle is left, or was.
        case parking(Int)
        case end
        indirect case returning(Row)
    }

    /// A departure that takes the place of a ride.
    enum Choice: Hashable {
        /// `ride`: the position of the one that goes away.
        case coming(Ride.Alternative, ride: Int)
        case failed(RunID, BackendError)
    }

    let open: OpenJourney
    let returning: ReturnModel?
    /// The return uses the same rows and map interactions, with its own stops and directions open.
    private(set) var returnLine: JourneyModel?
    private weak var outbound: JourneyModel?
    private(set) var journey: Journey
    private(set) var paths: [MapPath]
    /// Of the vehicles of the rides that are still to end, when their feeds say where they are.
    private(set) var motions: [Ride.ID: VehicleMotion] = [:]
    private(set) var failure: BackendError?
    /// `nil` for a journey without rides: nothing in it gets old.
    private(set) var receivedAt: Date?
    private(set) var now = Date.now
    private(set) var attempt = 0
    /// When the server last told the other departures too.
    private var othersKnownAt: Date?
    private(set) var choice: Choice?
    /// The answers that have come since the tap on it.
    @ObservationIgnored private var newsSinceChoice: [JourneyNews] = []
    private(set) var details: Set<Detail> = []
    /// The leg that the map shows alone, by its position.
    private(set) var legOnMap: Int?
    /// The panel and the first visible row before the map showed a leg.
    private var before = (height: PanelHeight.full, row: Row?.none)
    /// Where the list goes while the panel moves.
    var rowToShow: Row?
    let scroll = ScrollMemory<Row>()

    /// Of the shared vehicles of the journey.
    private(set) var sites: [String: URL] = [:]
    private(set) var stations: [SharingStation.ID: SharingStation] = [:]

    private let list: JourneysModel
    let backend: BackendClient
    /// What VoiceOver has said, or found on the page when it was opened.
    @ObservationIgnored private var announced: Set<JourneyWarning.Topic>

    init(open: OpenJourney, list: JourneysModel, backend: BackendClient, returning: ReturnModel? = nil) {
        self.open = open
        self.list = list
        self.backend = backend
        self.returning = returning
        journey = open.journey
        paths = open.journey.mapPaths
        receivedAt = open.journey.legs.compactMap { $0.ride?.knownAt }.max()
        announced = Set(open.journey.warnings(at: .now).map(\.topic))
        if self.returning != nil { updateReturn(updateList: false) }
    }

    /// To open the same page after a relaunch.
    var current: OpenJourney {
        if let outbound, let visit = outbound.returning?.visit { return visit.open(journey, from: outbound.open.route) }
        return OpenJourney(journey: journey, request: open.request, route: open.route, visit: returning?.visit)
    }

    var page: Page { .journey(current) }

    func updateReturn(updateList: Bool = true) {
        guard let returning else { return }
        if updateList { list.replace(journey.id, with: journey, visit: returning.visit) }
        guard let back = returning.selected else {
            returnLine = nil
            return
        }
        if let line = returnLine, line.journey.id == back.id, line.journey.legs.count == back.legs.count {
            // News for the same ride must not close the stops the traveller is reading.
            if line.journey != back {
                line.journey = back
                line.paths = back.mapPaths
            }
            return
        }
        let open = returning.visit.open(back, from: open.route)
        let line = JourneyModel(open: open, list: list, backend: backend)
        line.outbound = self
        returnLine = line
    }

    var isReturnLine: Bool { outbound != nil }
    var notBefore: Date? { outbound?.returning?.visit.earliest.instant }
    /// Permissions can take long enough for a new prediction to rule out the return that was tapped.
    var canStart: Bool {
        guard let outbound else { return !hasArrived }
        guard let returning = outbound.returning, returning.selected == journey else { return false }
        return returning.visit.earliest.instant <= .now
    }
    var hasArrived: Bool { returning?.visit.hasArrived == true }
    var onMap: JourneyModel {
        if let returnLine, hasArrived || returnLine.legOnMap != nil { return returnLine }
        return self
    }

    func key(_ row: Row) -> Row { isReturnLine ? .returning(row) : row }
    var lineScroll: ScrollMemory<Row> { outbound?.scroll ?? scroll }

    // MARK: Refresh

    func retry() { attempt += 1 }

    func refresh() async -> Duration? {
        guard !hasArrived else { return nil }
        let (asked, asksOthers) = (Date.now, showsOthers)
        do {
            let news = try await backend.news(of: journey, from: open.request, alternatives: asksOthers, at: asked)
            try Task.checkCancellation()
            failure = nil
            // The server answers again: the departure that it did not give can be taken now.
            if case .failed = choice { choice = nil }
            // The journey is over.
            guard let news else { return nil }
            receivedAt = asked
            if asksOthers { othersKnownAt = asked }
            if case .coming = choice { newsSinceChoice.append(news) }
            show(journey.updated(with: news))
            await follow()
            // The answer has broken the journey: what to take instead is needed now.
            if showsOthers, !asksOthers { return .zero }
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
        }
        return Refresh.pause(after: failure)
    }

    /// Whether other departures are on the screen. They cost the server more than the rest.
    private var showsOthers: Bool {
        journey.obstacle != nil || journey.doubtfulRide(at: now) != nil || journey.changes.contains { $0.verdict == .tight }
            || journey.legs.indices.contains(where: showsOthers(of:))
    }

    /// The button that closes the list goes away with the ride. So it does after a ride that cannot be taken: what leaves then
    /// depends on what the traveller takes instead of that one, and the backend gives none, which does not mean that there is
    /// none.
    private func showsOthers(of ride: Int) -> Bool {
        details.contains(.departures(ride)) && !journey.isBehindOrLost(ride, at: now)
    }

    /// Where no other departure is shown the operator has none: the server has said so, and not long ago.
    var knowsOthers: Bool { othersKnownAt.map { now.timeIntervalSince($0) < Refresh.liveLimit } == true }

    /// The updates fail, and the times are not live any more: the rides lose their tints.
    var isFailedAndOld: Bool {
        if let returning = outbound?.returning {
            return returning.failure != nil && now.timeIntervalSince(returning.receivedAt) > Refresh.liveLimit
        }
        return failure != nil && receivedAt.map { now.timeIntervalSince($0) > Refresh.liveLimit } == true
    }

    /// Whether the last answer tells of now: another one comes every 30 seconds.
    var isCurrent: Bool { failure == nil && receivedAt.map { now.timeIntervalSince($0) < 60 } == true }

    func tick() -> Duration {
        now = .now
        returnLine?.now = now
        // Opening a pair fixes the outbound. Someone checking the bus home may have walked here hours ago.
        if returning == nil, let moved = journey.moved(to: now) { show(moved) }
        if motions.values.contains(where: { $0.isLost(at: now) }) { motions = motions.filter { !$0.value.isLost(at: now) } }
        return .seconds(5)
    }

    private func show(_ new: Journey) {
        let old = journey.id
        journey = new
        if returning?.isGuided != true { returning?.predict(arrival: new.arrival?.instant) }
        list.replace(old, with: new, visit: returning?.visit)
        let new = new.mapPaths
        if new != paths { paths = new }
        for warning in journey.warnings(at: now) where announced.insert(warning.topic).inserted { VoiceOver.say(warning.spoken) }
    }

    // MARK: The vehicles

    var vehicles: [MapVehicle] {
        journey.legs.compactMap { leg in
            leg.ride.flatMap { ride in motions[ride.id].map { MapVehicle(line: ride.line, motion: $0) } }
        }
    }

    /// Those that come to the stop of the traveller too.
    private func follow() async {
        var new: [Ride.ID: VehicleMotion] = [:]
        for (index, leg) in journey.legs.enumerated() {
            guard let ride = leg.ride, ride.refusal == nil, !journey.isBehind(index, at: now) else { continue }
            new[ride.id] = await leg.motion(after: motions[ride.id], at: .now)
        }
        new = new.filter { !$0.value.isLost(at: now) }
        if new != motions { motions = new }
    }

    // MARK: What the page shows

    var rows: [Row] {
        var rows = [Row.summary] + journey.warnings(at: now).map { .warning($0.topic) }
        if journey.doubtfulRide(at: now) != nil { rows.append(.doubt) }
        if !journey.alerts.isEmpty { rows.append(.alerts) }
        return rows + line + (returnLine?.line.map(Row.returning) ?? [])
    }

    /// Those of the line, from the start to the end. A stop of the place that the traveller chose is itself the start, or the
    /// end: the row of its ride says it.
    var line: [Row] {
        var rows = journey.startsAtStop ? [] : [Row.start]
        for (index, leg) in journey.legs.enumerated() {
            switch leg.kind {
            case .walk:
                // The step from a door to the stop in front of it is no walk.
                if leg.minutes > 0 || leg.distance > 50 || journey.change(at: index) != nil { rows.append(.leg(index)) }
                if details.contains(.directions(index)) {
                    rows += leg.directions.enumerated().map { .direction(index, $0, $1) }
                }
            case .ride(let ride):
                if index > 0, journey.legs[index - 1].ride != nil { rows.append(.change(index)) }
                rows += [.leg(index), .more(index)]
                if details.contains(.stops(index)) { rows += ride.passes.indices.map { .pass(index, $0) } }
                if showsOthers(of: index) {
                    let others = journey.others(forRideAt: index, at: now)
                    rows += others.isEmpty ? [.noOther(index)] : others.map { .other(index, $0.run) }
                    rows.append(.allOperators(index))
                }
                rows.append(.arrival(index))
            case .shared(let rental):
                rows.append(.leg(index))
                if rental.link != nil || sites[rental.systemID] != nil { rows.append(.more(index)) }
                if !leg.endsAtDestination { rows.append(.arrival(index)) }
            case .own:
                if let change = journey.change(at: index) { rows.append(.change(change.ride)) }
                // What the app remembers is under the place where the vehicle is.
                if leg.from.isVehiclePlace {
                    rows.append(.parking(index))
                    if journey.vehiclePlace(at: index, is: list.saved.places.parked) { rows.append(.more(index)) }
                }
                rows.append(.leg(index))
                if details.contains(.directions(index)) {
                    rows += leg.directions.enumerated().map { .direction(index, $0, $1) }
                }
                if leg.to.isVehiclePlace { rows += [.parking(index), .more(index)] }
            }
        }
        return journey.endsAtStop ? rows : rows + [.end]
    }

    func toggle(_ detail: Detail) {
        guard details.insert(detail).inserted else {
            details.remove(detail)
            return
        }
        // Those that are known can be of an hour ago.
        if case .departures = detail { attempt += 1 }
    }

    /// Lowers the panel, so that the map shows a leg. `nil`: the whole journey, with the panel and the list as they were.
    func showOnMap(_ leg: Int?, _ map: MapModel, _ router: Router) {
        if leg != nil, legOnMap == nil {
            before = (router.height, lineScroll.firstVisible)
            outbound?.legOnMap = nil
            returnLine?.legOnMap = nil
        }
        legOnMap = leg
        let owner = outbound ?? self
        owner.rowToShow = leg.map { key(.leg($0)) } ?? before.row ?? .summary
        // The vehicle can still be on its way to the stop.
        let vehicle = leg.flatMap { journey.legs[$0].ride }.flatMap { motions[$0.id]?.place.coordinate }
        let points = leg.map { paths[$0].points } ?? owner.onMap.paths.flatMap(\.points)
        if let area = Area(around: points + [vehicle].compactMap(\.self)) { map.show(area) }
        if leg == nil { router.height = before.height } else if router.height == .full { router.height = .half }
    }

    /// The traveller has pulled the panel over the map.
    func hidesMap(_ map: MapModel) {
        guard onMap.legOnMap != nil else { return }
        returnLine?.legOnMap = nil
        legOnMap = nil
        if let area = Area(around: onMap.paths.flatMap(\.points)) { map.show(area) }
    }

    // MARK: Another departure

    /// Puts it in the place of the ride at `index`, with `takeChoice()`.
    func take(_ other: Ride.Alternative, forRideAt index: Int) {
        if case .coming = choice { return }
        (choice, newsSinceChoice) = (.coming(other, ride: index), [])
    }

    /// A task of the page: who goes back before the answer does not want it any more.
    func takeChoice() async {
        let asked = choice
        guard case .coming(let other, let index) = asked else { return }
        do {
            let trip = try await backend.trip(other.run)
            // Turning the phone makes a second page, which can have been faster.
            guard !Task.isCancelled, choice == asked else { return }
            let known = newsSinceChoice.count
            let chosen = try await Self.journey(
                journey, taking: other, forRideAt: index, trip: trip, of: open.request, backend)
            guard !Task.isCancelled, choice == asked else { return }
            guard let chosen else { throw BackendError.notFound }
            // The way to it can take seconds. It was made of the journey as it was before the news that have come since then.
            let new = newsSinceChoice.dropFirst(known).reduce(chosen) { $0.updated(with: $1) }
            (choice, details, legOnMap, othersKnownAt) = (nil, [], nil, nil)
            show(new)
            // The row that was tapped is gone.
            if let arrival = new.arrival {
                VoiceOver.say(String(localized: "Viaggio cambiato, arrivi \(arrival.moment(from: now, isSpoken: true))"))
            }
            // The other rides, as they stand with it.
            attempt += 1
        } catch is CancellationError {
        } catch {
            let failure = error as? BackendError ?? .broken("\(error)")
            choice = .failed(other.run, failure)
            VoiceOver.say(failure.title)
        }
    }

    /// The part of the line of the run is looked for among thousands of points. The way to another stop is asked for.
    @concurrent
    private static func journey(
        _ journey: Journey, taking other: Ride.Alternative, forRideAt index: Int, trip: Trip, of request: JourneyRequest,
        _ backend: BackendClient
    ) async throws -> Journey? {
        try await journey.taking(other, forRideAt: index, trip: trip, of: request, at: .now) { start, end in
            try await backend.walk(from: start, to: end, pace: request.options.pace)
        }
    }

    func search(_ route: Route, _ router: Router) {
        if route == open.route, let page = router.path.lastIndex(of: .journeys(route)) {
            // The same question again: its list is the page before this one.
            router.path.removeSubrange((page + 1)...)
            list.searchAgain()
        } else {
            router.show(route)
        }
    }

    /// How to go on from the stop where a ride of `journey` starts: with a departure that breaks the connections, or with
    /// anything when it is `nil`. Who has not left yet starts where the journey does.
    func route(fromRideAt index: Int, of journey: Journey, toCatch other: Ride.Alternative?) -> Route {
        let search = journey.search(fromRideAt: index, toCatch: other, of: open.request, at: .now)
        var route = open.route
        route.time = search.time
        if (search.origin, search.originPlace) != (open.request.origin, open.request.originPlace) {
            // A new one-way search from a transfer stop must not turn it into the destination on the way home.
            route.minimumStay = nil
            // With the bicycle on board, the search can start at the stop where the previous ride ends.
            let stops = journey.legs.filter { $0.ride != nil }.flatMap { [$0.from, $0.to] }
            let name = stops.first { $0.coordinate == search.origin }?.name ?? journey.legs[index].from.name
            // Not as a stop, which would stand for all of its place.
            route.origin = .chosen(.address(Address(kind: .stop, name: name, coordinate: search.origin)))
        }
        if search.options.own != open.request.options.own { route.isWithoutVehicle = true }
        return route
    }

    /// What else leaves at about the time of a ride, whoever runs it.
    func route(insteadOfRideAt index: Int, of journey: Journey) -> Route {
        var route = route(fromRideAt: index, of: journey, toCatch: nil)
        // The first search can have begun hours before the ride, and its list ends with it.
        if route.origin == open.route.origin {
            let start = journey.departure.instant - 300
            route.time = start > .now ? .departure(start) : .now
        }
        return route
    }

    // MARK: Shared vehicles

    /// The site of the operators, for who does not have their app, and the free docks. The page is complete without them.
    func loadSharing() async -> Duration? {
        let ends = journey.legs.compactMap { leg in
            if case .shared = leg.kind { leg.to } else { nil }
        }
        guard !ends.isEmpty else { return nil }
        if sites.isEmpty, let systems = try? await backend.sharingSystems() {
            sites = Dictionary(systems.compactMap { system in system.url.map { (system.id, $0) } }) { first, _ in first }
        }
        for end in ends {
            guard case .station(let id) = end.kind else { continue }
            let station = try? await backend.sharingStation(id, at: end.coordinate)
            guard !Task.isCancelled else { return nil }
            // Without an answer nothing is known any more: docks fill up in minutes.
            stations[id] = station
        }
        return .seconds(60)
    }
}

nonisolated extension Journey {
    /// The change that begins with a walk, or with a way on the own bicycle: from one ride to the next, without a shared
    /// vehicle in between.
    func change(at way: Int) -> Change? {
        guard way > 0, legs[way - 1].ride != nil else { return nil }
        return legs[way...].firstIndex { $0.mode != .walk && !$0.isOnOwnVehicle }.flatMap(change(before:))
    }

    func change(before ride: Int) -> Change? { changes.first { $0.ride == ride } }

    /// Those that keep the connections first.
    func others(forRideAt index: Int, at now: Date) -> [Ride.Alternative] {
        let others = alternatives(forRideAt: index, at: now)
        return others.filter(\.keepsConnections) + others.filter { !$0.keepsConnections }
    }

    /// The ride, or the walk, is over.
    func isBehind(_ leg: Int, at now: Date) -> Bool { legs[leg].arrival.best.instant < now }

    /// Nobody needs to read it: it is over, or the journey breaks before it.
    func isBehindOrLost(_ leg: Int, at now: Date) -> Bool { isBehind(leg, at: now) || obstacle.map { $0.ride < leg } == true }
}
