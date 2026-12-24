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
        /// Between two rides without a walk.
        case change(Int)
        case leg(Int)
        /// What a leg has more, after a tap.
        case more(Int)
        case pass(Int, Int), direction(Int, Int, WalkDirection), other(Int, RunID), noOther(Int)
        case arrival(Int)
        case end
    }

    /// A departure that takes the place of a ride.
    enum Choice: Hashable {
        /// `ride`: the position of the one that goes away.
        case coming(Ride.Alternative, ride: Int)
        case failed(RunID, BackendError)
    }

    let open: OpenJourney
    private(set) var journey: Journey
    private(set) var paths: [MapPath]
    /// Of the vehicles of the rides that are still to end, when their feeds say where they are.
    private(set) var motions: [RunID: VehicleMotion] = [:]
    private(set) var failure: BackendError?
    /// `nil` for a journey without rides: nothing in it gets old.
    private(set) var receivedAt: Date?
    private(set) var now = Date.now
    private(set) var attempt = 0
    /// When the server last told the other departures too.
    private var othersKnownAt: Date?
    private(set) var choice: Choice?
    private(set) var details: Set<Detail> = []
    /// The leg that the map shows alone, by its position.
    private(set) var legOnMap: Int?
    /// The panel and the first visible row before the map showed a leg.
    private var before = (height: PanelHeight.full, row: Row?.none)
    /// Where the list goes while the panel moves.
    var rowToShow: Row?
    var scroll = ScrollMemory<Row>()

    /// Of the shared vehicles of the journey.
    private(set) var sites: [String: URL] = [:]
    private(set) var stations: [SharingStation.ID: SharingStation] = [:]

    private let list: JourneysModel
    private let backend: BackendClient
    /// What VoiceOver has said, or found on the page when it was opened.
    @ObservationIgnored private var announced: Set<JourneyWarning.Topic>

    init(open: OpenJourney, list: JourneysModel, backend: BackendClient) {
        self.open = open
        self.list = list
        self.backend = backend
        journey = open.journey
        paths = open.journey.mapPaths
        receivedAt = open.journey.legs.compactMap { $0.ride?.knownAt }.max()
        announced = Set(open.journey.warnings(at: .now).map(\.topic))
    }

    /// To open the same page after a relaunch.
    var page: Page { .journey(OpenJourney(journey: journey, request: open.request, route: open.route)) }

    // MARK: Refresh

    func retry() { attempt += 1 }

    func refresh() async -> Duration? {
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

    /// The button that closes the list goes away with the ride.
    private func showsOthers(of ride: Int) -> Bool {
        details.contains(.departures(ride)) && !journey.isBehind(ride, at: now)
    }

    /// Where no other departure is shown there is none: the server has said so, and not long ago.
    var knowsOthers: Bool { othersKnownAt.map { now.timeIntervalSince($0) < Refresh.liveLimit } == true }

    func tick() -> Duration {
        now = .now
        if let moved = journey.moved(to: now) { show(moved) }
        if motions.values.contains(where: { $0.isLost(at: now) }) { motions = motions.filter { !$0.value.isLost(at: now) } }
        return .seconds(5)
    }

    private func show(_ new: Journey) {
        let old = journey.id
        journey = new
        list.replace(old, with: new)
        let new = new.mapPaths
        if new != paths { paths = new }
        for warning in journey.warnings(at: now) where announced.insert(warning.topic).inserted { announce(warning.spoken) }
    }

    // MARK: The vehicles

    var vehicles: [MapVehicle] {
        journey.legs.compactMap { leg in
            leg.ride.flatMap { ride in motions[ride.run].map { MapVehicle(line: ride.line, motion: $0) } }
        }
    }

    /// Those that come to the stop of the traveller too: before it they are not on the line of the leg.
    private func follow() async {
        var new: [RunID: VehicleMotion] = [:]
        for (index, leg) in journey.legs.enumerated() {
            guard let ride = leg.ride, let vehicle = ride.vehicle, ride.refusal == nil, !journey.isBehind(index, at: now) else {
                continue
            }
            if let known = motions[ride.run] {
                new[ride.run] = known
            } else {
                new[ride.run] = VehicleMotion(vehicle, track: await Track.made(of: leg.path, stops: leg.stops))
            }
            new[ride.run]?.take(vehicle, at: .now)
        }
        new = new.filter { !$0.value.isLost(at: now) }
        if new != motions { motions = new }
    }

    private func announce(_ text: String) {
        var text = AttributedString(text)
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }

    // MARK: What the page shows

    var rows: [Row] {
        var rows = [Row.summary] + journey.warnings(at: now).map { .warning($0.topic) }
        if journey.doubtfulRide(at: now) != nil { rows.append(.doubt) }
        if !journey.alerts.isEmpty { rows.append(.alerts) }
        return rows + line
    }

    /// Those of the line, from the start to the end.
    var line: [Row] {
        var rows = [Row.start]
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
                }
                rows.append(.arrival(index))
            case .shared:
                rows += [.leg(index), .more(index)]
                if !leg.endsAtDestination { rows.append(.arrival(index)) }
            }
        }
        return rows + [.end]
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
        if leg != nil, legOnMap == nil { before = (router.height, scroll.firstVisible) }
        legOnMap = leg
        rowToShow = leg.map { .leg($0) } ?? before.row ?? .summary
        // The vehicle can still be on its way to the stop.
        let vehicle = leg.flatMap { journey.legs[$0].ride }.flatMap { motions[$0.run]?.place.coordinate }
        let points = leg.map { paths[$0].points } ?? paths.flatMap(\.points)
        if let area = Area(around: points + [vehicle].compactMap(\.self)) { map.show(area) }
        if leg == nil { router.height = before.height } else if router.height == .full { router.height = .half }
    }

    /// The traveller has pulled the panel over the map.
    func hidesMap(_ map: MapModel) {
        guard legOnMap != nil else { return }
        legOnMap = nil
        if let area = Area(around: paths.flatMap(\.points)) { map.show(area) }
    }

    // MARK: Another departure

    /// Puts it in the place of the ride at `index`, with `takeChoice()`.
    func take(_ other: Ride.Alternative, forRideAt index: Int) {
        if case .coming = choice { return }
        choice = .coming(other, ride: index)
    }

    /// A task of the page: who goes back before the answer does not want it any more.
    func takeChoice() async {
        let asked = choice
        guard case .coming(let other, let index) = asked else { return }
        do {
            let trip = try await backend.trip(other.run)
            // Turning the phone makes a second page, which can have been faster.
            guard !Task.isCancelled, choice == asked else { return }
            let new = try await Self.journey(
                journey, taking: other, forRideAt: index, trip: trip, pace: open.request.options.pace, backend)
            guard !Task.isCancelled, choice == asked else { return }
            guard let new else { throw BackendError.notFound }
            (choice, details, legOnMap, othersKnownAt) = (nil, [], nil, nil)
            show(new)
            // The row that was tapped is gone.
            if let arrival = new.arrival {
                announce(String(localized: "Viaggio cambiato, arrivi \(arrival.moment(from: now, isSpoken: true))"))
            }
            // The other rides, as they stand with it.
            attempt += 1
        } catch is CancellationError {
        } catch {
            let failure = error as? BackendError ?? .broken("\(error)")
            choice = .failed(other.run, failure)
            announce(failure.title)
        }
    }

    /// The part of the line of the run is looked for among thousands of points. The way to another stop is asked for.
    @concurrent
    private static func journey(
        _ journey: Journey, taking other: Ride.Alternative, forRideAt index: Int, trip: Trip, pace: JourneyOptions.Pace,
        _ backend: BackendClient
    ) async throws -> Journey? {
        try await journey.taking(other, forRideAt: index, trip: trip, at: .now) { start, end in
            try await backend.walk(from: start, to: end, pace: pace)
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
        let stop = journey.legs[index].from
        if search.origin != open.request.origin, case .stop(let id) = stop.kind, let ride = journey.legs[index].ride {
            let place = Place(
                name: stop.name, coordinate: stop.coordinate, modes: [ride.line.mode],
                stops: [Stop(id: id, name: stop.name, coordinate: stop.coordinate)], lineCount: 0)
            route.origin = .chosen(.stop(SavedStop(place)))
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

nonisolated extension Leg {
    /// Of a ride, from the first to the last.
    var stops: [Stop] {
        func stop(_ end: LegEnd) -> [Stop] {
            if case .stop(let id) = end.kind { [Stop(id: id, name: end.name, coordinate: end.coordinate)] } else { [] }
        }
        return stop(from) + (ride?.passes.map(\.stop) ?? []) + stop(to)
    }
}

nonisolated extension Journey {
    /// The change that begins with a walk: from one ride to the next, without a shared vehicle in between.
    func change(at walk: Int) -> Change? {
        guard walk > 0, legs[walk - 1].ride != nil else { return nil }
        return legs[walk...].firstIndex { $0.mode != .walk }.flatMap(change(before:))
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
