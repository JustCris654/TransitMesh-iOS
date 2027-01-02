import Domain
import Foundation
import SwiftProtobuf

/// The questions that the app asks to the backend, in the types of `Domain`.
///
/// The only part of the app that knows the wire format. Every function throws a
/// `BackendError`, or a `CancellationError` when its task is cancelled.
public struct BackendClient: Sendable {
    public let server: URL
    let session: URLSession

    public init(server: URL, session: URLSession = .shared) {
        self.server = server
        // The timeout of a request counts only silence: an answer that comes bit by bit could take minutes. This time
        // is enough for the largest one, about 100 kB, on a slow mobile network.
        let configuration = session.configuration
        configuration.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: configuration)
    }

    // Every question is `@concurrent`: decoding and converting must not run on the main thread, where the app asks.

    /// What the server covers, and the sources of its data.
    @concurrent
    public func coverage() async throws -> Coverage {
        try Coverage(try await call("PlannerService/GetInfo", Transitmesh_V1_GetInfoRequest()))
    }

    /// The most important places of an area: those with rail first, then those with more lines.
    /// `limit` `nil`: all of them.
    @concurrent
    public func places(in area: Area, limit: Int?) async throws -> [Place] {
        try answered(try await placeMessage(for: area, limit: limit).places, Place.init)
    }

    /// All the pages as one message of the network, which is also how `PlaceStore` saves it.
    @concurrent
    func placeMessage(for area: Area, limit: Int?) async throws -> Transitmesh_V1_ListPlacesInBboxResponse {
        var missing: Set<String> = []
        let places = try await pages(limit: limit ?? .max) { token in
            let answer: Transitmesh_V1_ListPlacesInBboxResponse = try await call(
                "MobilityService/ListPlacesInBbox",
                Transitmesh_V1_ListPlacesInBboxRequest.with {
                    $0.bbox = area.wire
                    $0.pageSize = Int32(clamping: min(1000, limit ?? 1000))
                    $0.pageToken = token
                })
            missing.formUnion(answer.unavailableFeeds)
            return (answer.places, answer.nextPageToken)
        }
        // A place can come twice when the data of the server changes between two pages.
        var seen: Set<StopID> = []
        return .with {
            $0.places = places.filter { place in
                place.stops.first.map { seen.insert(StopID(feed: $0.feedID, stop: $0.stopID)).inserted } ?? true
            }
            $0.unavailableFeeds = missing.sorted()
        }
    }

    /// For each stop the place that holds it now, in the order of the request. `nil` when the server does not have the
    /// stop: it is gone with a new timetable, or its feed is one of `Coverage.missingFeeds` and can be back at any time.
    @concurrent
    public func places(holding stops: [StopID]) async throws -> [Place?] {
        try await inGroups(of: stops) { group in
            let answer: Transitmesh_V1_GetPlacesResponse = try await call(
                "MobilityService/GetPlaces", Transitmesh_V1_GetPlacesRequest.with { $0.stops = group.map(\.wire) })
            guard answer.places.count == group.count else { throw BackendError.broken("other places than those asked") }
            return try answer.places.map { $0.stops.isEmpty ? nil : try Place($0) }
        }.flatMap { $0 }
    }

    /// The place of each saved stop now. When a stop is gone with a new timetable: the place with its name near its
    /// position, else one with the same means at its very position. `nil`: there is none, or its feed is one of
    /// `missingFeeds` and can be back at any time. In the order of the request.
    @concurrent
    public func places(of saved: [SavedStop]) async throws -> (places: [Place?], missingFeeds: Set<String>) {
        var found = try await places(holding: saved.map(\.id))
        var missing: Set<String> = []
        for (index, stop) in saved.enumerated() where found[index] == nil && !missing.contains(stop.id.feed) {
            let at = stop.coordinate
            // 450 metres to each side.
            let area = Area(
                south: at.latitude - 0.004, west: at.longitude - 0.006, north: at.latitude + 0.004, east: at.longitude + 0.006)
            let answer = try await placeMessage(for: area, limit: nil)
            missing.formUnion(answer.unavailableFeeds)
            guard !missing.contains(stop.id.feed) else { continue }
            let near = try answered(answer.places, Place.init)
                .sorted { $0.coordinate.distance(to: at) < $1.coordinate.distance(to: at) }
            found[index] =
                near.first { SavedStop($0).hasNameAndPosition(of: stop) }
                ?? near.first { $0.coordinate.distance(to: at) <= 50 && !Set($0.modes).isDisjoint(with: stop.modes) }
        }
        return (found, missing)
    }

    /// Places by name or town, the best ones first. `missingFeeds`: as in `Coverage`. What the traveller looks for could
    /// be one of their stops.
    @concurrent
    public func places(
        named text: String, near: Coordinate?, limit: Int
    ) async throws -> (places: [Place], missingFeeds: [String]) {
        let answer: Transitmesh_V1_SearchStopsResponse = try await call(
            "MobilityService/SearchStops",
            Transitmesh_V1_SearchStopsRequest.with {
                $0.query = String(text.prefix(200))
                if let near { $0.near = near.wire }
                $0.limit = Int32(clamping: limit)
            })
        return (try answered(answer.places, Place.init), answer.unavailableFeeds)
    }

    /// The next departures of a group of stops, from any feed. `start` `nil`: now.
    /// `perLine`: only the first ones for each stop, line and direction.
    @concurrent
    public func departures(from stops: [StopID], start: Date?, window: Duration, perLine: Int?) async throws -> DepartureBoard {
        let boards = try await inGroups(of: stops) { group in
            try DepartureBoard(
                try await call(
                    "MobilityService/ListDepartures",
                    Transitmesh_V1_ListDeparturesRequest.with {
                        $0.stops = group.map(\.wire)
                        $0.from = start?.formatted(.iso8601) ?? ""
                        $0.windowS = UInt32(clamping: window.components.seconds)
                        if let perLine { $0.maxPerLine = UInt32(clamping: perLine) }
                    }))
        }
        return DepartureBoard(merging: boards)
    }

    @concurrent
    public func trip(_ run: RunID) async throws -> Trip {
        let answer: Transitmesh_V1_GetTripResponse = try await call(
            "MobilityService/GetTrip",
            Transitmesh_V1_GetTripRequest.with {
                $0.feedID = run.feed
                $0.tripID = run.trip
                $0.date = run.serviceDate
            })
        return try Trip(answer, run: run)
    }

    /// All the lines of a feed, for data that have only their ids.
    @concurrent
    public func lines(of feed: String) async throws -> [Line] {
        let lines = try await pages { token in
            let answer: Transitmesh_V1_ListRoutesResponse = try await call(
                "MobilityService/ListRoutes",
                Transitmesh_V1_ListRoutesRequest.with {
                    $0.feedID = feed
                    $0.pageSize = 1000
                    $0.pageToken = token
                })
            return (answer.routes, answer.nextPageToken)
        }
        return try answered(lines, Line.init)
    }

    @concurrent
    public func journeys(_ request: JourneyRequest) async throws -> JourneyPlan {
        try JourneyPlan(try await call("PlannerService/Plan", request.wire, timeout: 20), to: request)
    }

    @concurrent
    public func roundTrips(_ request: JourneyRequest, minimumMinutes: Int) async throws -> RoundTripPlan {
        guard minimumMinutes > 0, minimumMinutes <= Int(UInt32.max) / 60 else {
            throw BackendError.broken("invalid minimum stay")
        }
        let question = Transitmesh_V1_PlanRoundTripRequest.with {
            $0.outbound = request.wire
            $0.minimumStayS = UInt32(minimumMinutes * 60)
        }
        return try RoundTripPlan(
            try await call("PlannerService/PlanRoundTrip", question, timeout: 20), to: request, minimumMinutes: minimumMinutes)
    }

    /// The way on foot between two places of a journey, leaving now. For `Journey.taking`, which moves it to its time.
    @concurrent
    public func walk(from start: LegEnd, to end: LegEnd, pace: JourneyOptions.Pace) async throws -> Leg {
        let onFoot = JourneyOptions(avoided: Set(Mode.transit), pace: pace)
        let plan = try await journeys(
            JourneyRequest(origin: start.coordinate, destination: end.coordinate, options: onFoot))
        guard let way = plan.journeys.first, way.legs.count == 1, var walk = way.legs.first, walk.mode == .walk else {
            throw BackendError.notFound
        }
        (walk.from, walk.to) = (start, end)
        return walk
    }

    /// What is known at `now` of the rides of `journey` that are not over, for `Journey.updated(with:)`. `nil` when none
    /// is left: nothing will change any more.
    ///
    /// `request` is the search that the journey comes from. Without `alternatives` those already known stay: they cost
    /// the server more than the rest, so ask for them while they are on the screen.
    @concurrent
    public func news(
        of journey: Journey, from request: JourneyRequest, alternatives: Bool, at now: Date
    ) async throws -> JourneyNews? {
        let left = journey.ridesLeft(at: now)
        guard let first = left.first else { return nil }
        // Always a time: without one the traveller would be on board, which the app does not know, and somebody who waits for
        // a late vehicle needs the other departures. What leaves more than an hour before the journey is no choice, and the
        // server would look at all of it.
        var earliest = max(now, journey.departure.instant - 3600)
        if case .departure(let asked) = request.time { earliest = max(earliest, asked) }
        return try await news(
            of: journey, rides: left, readyAt: journey.canBeAtStop(of: first, leaving: earliest), from: request,
            alternatives: alternatives, at: now)
    }

    /// The same for who knows where the traveller is, as a guidance does. `rides`: their positions in the legs, at least one.
    /// `readyAt`: when they can be at the stop of the first one, `nil` on board of it.
    @concurrent
    public func news(
        of journey: Journey, rides: [Int], readyAt: Date?, from request: JourneyRequest, alternatives: Bool, at now: Date
    ) async throws -> JourneyNews {
        let answer: Transitmesh_V1_RefreshItineraryResponse = try await call(
            "PlannerService/RefreshItinerary",
            journey.question(of: rides, readyAt: readyAt, from: request, alternatives: alternatives))
        return try JourneyNews(
            answer, of: rides, in: journey, isAboard: readyAt == nil, alternatives: alternatives, at: now)
    }

    @concurrent
    public func vehicles(in area: Area) async throws -> [Vehicle] {
        try await vehicles(where: .with { $0.bbox = area.wire })
    }

    @concurrent
    public func vehicles(of line: LineID) async throws -> [Vehicle] {
        try await vehicles(
            where: .with {
                $0.feedID = line.feed
                $0.routeID = line.route
            })
    }

    private func vehicles(where filter: Transitmesh_V1_ListVehiclePositionsRequest) async throws -> [Vehicle] {
        let vehicles = try await pages { token in
            var question = filter
            question.pageSize = 5000
            question.pageToken = token
            let answer: Transitmesh_V1_ListVehiclePositionsResponse = try await call(
                "RealtimeService/ListVehiclePositions", question)
            return (answer.vehicles, answer.nextPageToken)
        }
        return try answered(vehicles, Vehicle.init)
    }

    @concurrent
    public func sharingSystems() async throws -> [SharingSystem] {
        let answer: Transitmesh_V1_ListSharingSystemsResponse = try await call(
            "SharingService/ListSharingSystems", Transitmesh_V1_ListSharingSystemsRequest())
        return try answered(answer.systems, SharingSystem.init)
    }

    @concurrent
    public func sharedVehicles(in area: Area, modes: Set<Mode>) async throws -> [SharedVehicle] {
        guard !modes.isDisjoint(with: Mode.shared) else { return [] }
        let vehicles = try await pages { token in
            let answer: Transitmesh_V1_ListSharingVehiclesResponse = try await call(
                "SharingService/ListSharingVehicles",
                Transitmesh_V1_ListSharingVehiclesRequest.with {
                    $0.bbox = area.wire
                    $0.modes = Mode.shared.filter(modes.contains).map(\.wire)
                    $0.pageSize = 5000
                    $0.pageToken = token
                })
            return (answer.vehicles, answer.nextPageToken)
        }
        return try answered(vehicles, SharedVehicle.init)
    }

    @concurrent
    public func sharingStations(in area: Area, modes: Set<Mode>) async throws -> [SharingStation] {
        guard !modes.isDisjoint(with: Mode.shared) else { return [] }
        let stations = try await pages { token in
            let answer: Transitmesh_V1_ListSharingStationsResponse = try await call(
                "SharingService/ListSharingStations",
                Transitmesh_V1_ListSharingStationsRequest.with {
                    $0.bbox = area.wire
                    $0.modes = Mode.shared.filter(modes.contains).map(\.wire)
                    $0.pageSize = 5000
                    $0.pageToken = token
                })
            return (answer.stations, answer.nextPageToken)
        }
        return try answered(stations, SharingStation.init)
    }

    /// What a station holds now. `nil`: the server does not have it any more.
    @concurrent
    public func sharingStation(_ id: SharingStation.ID, at point: Coordinate) async throws -> SharingStation? {
        try await sharingStations(in: Area(around: point, reach: 100), modes: Set(Mode.shared)).first { $0.id == id }
    }

    /// All the items of a list, page after page.
    private func pages<Item>(
        limit: Int = .max, _ page: (_ token: String) async throws -> (items: [Item], next: String)
    ) async throws -> [Item] {
        var items: [Item] = []
        var token = ""
        repeat {
            let (more, next) = try await page(token)
            // Else a server that does not move on would keep the phone asking forever.
            guard next.isEmpty || (next != token && !more.isEmpty) else { throw BackendError.broken("pages without end") }
            items += more
            token = next
        } while !token.isEmpty && items.count < limit
        return Array(items.prefix(limit))
    }

    /// The backend takes at most 200 stops at a time.
    private func inGroups<Answer: Sendable>(
        of stops: [StopID], _ ask: @Sendable @escaping (ArraySlice<StopID>) async throws -> Answer
    ) async throws -> [Answer] {
        let starts = Array(stride(from: 0, to: stops.count, by: 200))
        return try await withThrowingTaskGroup(of: (Int, Answer).self) { tasks in
            for start in starts {
                tasks.addTask { (start, try await ask(stops[start..<min(start + 200, stops.count)])) }
            }
            return try await tasks.reduce(into: [:]) { $0[$1.0] = $1.1 }.sorted { $0.key < $1.key }.map(\.value)
        }
    }
}
