import Domain
import Foundation

@testable import Guidance

/// A plan with the trips of its rides, as the web app has them: the two engines have the same tests. See `Plans/README.md`.
struct Plan {
    var request: JourneyRequest
    var journey: Journey
    /// Of its rides, and of the departures after them.
    var trips: [Trip]

    /// Metres from the start of the line of a leg, as the guide has it once it knows the trip.
    func track(_ index: Int) -> LegTrack {
        let leg = journey.legs[index]
        return trips.lazy.compactMap { LegTrack(leg, on: $0) }.first ?? LegTrack(leg)
    }
}

extension Plan {
    init(named name: String) throws {
        let file = Bundle.module.url(forResource: "Plans/\(name)", withExtension: "json")!
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let web = try decoder.decode(WebPlan.self, from: Data(contentsOf: file))
        self.init(
            request: JourneyRequest(web.request), journey: Journey(web.itinerary, trips: web.trips),
            trips: web.trips.map { Trip($0, routes: web.itinerary.routes) })
    }
}

// MARK: The form of the web app

struct WebPlan: Decodable {
    var request: WebRequest
    var itinerary: WebItinerary
    var trips: [WebTrip]
}

struct WebRequest: Decodable {
    struct Point: Decodable { var lat, lon: Double }
    var from, to: Point
    var departure: String?
    var avoidModes: [String]?
    var walkSpeedMps: Double?
}

struct WebItinerary: Decodable {
    var legs: [WebLeg]

    var routes: [String: WebRoute] {
        let rides = legs.compactMap { leg in leg.tripId.flatMap { id in leg.route.map { (id, $0) } } }
        let others = legs.flatMap { $0.alternatives.map { ($0.tripId, $0.route) } }
        return Dictionary(rides + others, uniquingKeysWith: { first, _ in first })
    }
}

struct WebRoute: Decodable {
    var routeId: String
    var agencyName, shortName, longName: String?
}

struct WebPlace: Decodable {
    var name: String
    var lat, lon: Double
    var stopId, feedId: String?
}

struct WebCall: Decodable {
    var stopId, name: String
    var lat, lon: Double
    var arrival, departure: String
    var isSkipped: Bool
    var realtimeState: String?
}

struct WebStep: Decodable {
    var maneuver, direction, name, crossedStreet: String?
    var startIndex, distanceM: Int
    var isAlongside, hasTrafficLights: Bool
}

struct WebAlternative: Decodable {
    var mode, feedId, tripId, departure, arrival: String
    var from, to: WebPlace
    var route: WebRoute
    var serviceDate, tripShortName, headsign: String?
    var fromIndex, toIndex: Int?
    var keepsConnections: Bool
}

struct WebLine: Decodable { var coordinates: [[Double]] }

struct WebLeg: Decodable {
    var mode, departure, arrival: String
    var from, to: WebPlace
    var durationS, distanceM: Int
    var route: WebRoute?
    var feedId, tripId, serviceDate, tripShortName, headsign, realtimeState: String?
    var scheduledDeparture, scheduledArrival: String?
    var fromIndex, toIndex: Int?
    var intermediateStops: [WebCall]
    var geometry: WebLine
    var alternatives: [WebAlternative]
    var tightChange: Bool
    var steps: [WebStep]?
}

struct WebTrip: Decodable {
    var feedId, tripId, serviceDate: String
    var headsign, realtimeState: String?
    var stops: [WebCall]
    var geometry: WebLine
}

// MARK: Into the types of the app

extension ServiceTime {
    /// "2026-12-23T16:58:00+01:00".
    init(web text: String) {
        let offset = text.hasSuffix("Z") ? 0 : Int(text.suffix(6).prefix(3))! * 3600
        self.init(instant: try! Date(text, strategy: .iso8601), offset: offset)
    }
}

extension [Coordinate] {
    init(_ line: WebLine) { self = line.coordinates.map { Coordinate(latitude: $0[1], longitude: $0[0]) } }
}

extension JourneyRequest {
    init(_ web: WebRequest) {
        self.init(
            origin: Coordinate(latitude: web.from.lat, longitude: web.from.lon),
            destination: Coordinate(latitude: web.to.lat, longitude: web.to.lon),
            time: web.departure.map { .departure(ServiceTime(web: $0).instant) } ?? .now,
            options: JourneyOptions(avoided: Set((web.avoidModes ?? []).compactMap(Mode.init(rawValue:)))))
    }
}

extension Journey {
    init(_ web: WebItinerary, trips: [WebTrip]) {
        self.init(legs: web.legs.map { Leg($0) })
        for index in rides {
            guard case .ride(var ride) = legs[index].kind else { continue }
            let end = rides.first { $0 > index } ?? legs.count
            let walk = legs[(index + 1)..<end].map(\.duration).reduce(0, +)
            ride.alternatives = web.legs[index].alternatives.map { Ride.Alternative($0, walkAfter: walk) }
            legs[index].kind = .ride(ride)
        }
    }
}

extension Leg {
    init(_ web: WebLeg) {
        let isTimetable = web.realtimeState == nil
        func time(_ best: String, _ scheduled: String?) -> RunTime {
            RunTime(
                best: ServiceTime(web: best), scheduled: (scheduled ?? (isTimetable ? best : nil)).map(ServiceTime.init(web:)))
        }
        self.init(
            kind: web.tripId == nil ? .walk((web.steps ?? []).map(WalkStep.init)) : .ride(Ride(web)), from: LegEnd(web.from),
            to: LegEnd(web.to), departure: time(web.departure, web.scheduledDeparture),
            arrival: time(web.arrival, web.scheduledArrival), distance: web.distanceM, path: [Coordinate](web.geometry))
        // The time that a walk takes, also where a simulated one has the clock of another.
        if web.tripId == nil { arrival.best.instant = departure.best.instant + Double(web.durationS) }
    }
}

extension LegEnd {
    init(_ web: WebPlace) {
        self.init(
            kind: web.stopId.map { .stop(StopID(feed: web.feedId ?? "", stop: $0)) } ?? .requested, name: web.name,
            coordinate: Coordinate(latitude: web.lat, longitude: web.lon))
    }
}

extension WalkStep {
    init(_ web: WebStep) {
        let names = [
            "slight_left": "slightLeft", "sharp_left": "sharpLeft", "slight_right": "slightRight", "sharp_right": "sharpRight",
        ]
        self.init(
            // One that the web app does not know has nothing to do, as in the conversion of the backend.
            action: web.maneuver.flatMap(Action.init(rawValue:)) ?? .carryOn,
            direction: web.direction.flatMap { Direction(rawValue: names[$0] ?? $0) }, way: nil, name: web.name,
            isNameOfStreetAlongside: web.isAlongside, crossedStreet: web.crossedStreet, hasTrafficLights: web.hasTrafficLights,
            start: web.startIndex, distance: web.distanceM)
    }
}

extension Line {
    init(_ web: WebRoute, feed: String, mode: Mode) {
        self.init(
            id: LineID(feed: feed, route: web.routeId), shortName: web.shortName, longName: web.longName, mode: mode,
            routeType: [.tram: 0, .rail: 2, .bus: 3, .ferry: 4][mode] ?? 3, operatorName: web.agencyName)
    }
}

extension Ride.Pass {
    init(_ web: WebCall, feed: String) {
        self.init(
            stop: Stop(web, feed: feed), arrival: ServiceTime(web: web.arrival), departure: ServiceTime(web: web.departure),
            isSkipped: web.isSkipped)
    }
}

extension Stop {
    init(_ web: WebCall, feed: String) {
        self.init(
            id: StopID(feed: feed, stop: web.stopId), name: web.name,
            coordinate: Coordinate(latitude: web.lat, longitude: web.lon))
    }
}

extension RunState {
    init(web state: String?) {
        self =
            switch state {
            case "updated": .live
            case "added": .added
            case "canceled": .canceled
            default: .timetable
            }
    }
}

extension Ride {
    init(_ web: WebLeg) {
        let feed = web.feedId!
        self.init(
            run: RunID(feed: feed, trip: web.tripId!, serviceDate: web.serviceDate!),
            line: Line(web.route!, feed: feed, mode: Mode(rawValue: web.mode)!), headsign: web.headsign,
            trainNumber: web.tripShortName, state: State(RunState(web: web.realtimeState)),
            knownAt: ServiceTime(web: web.departure).instant - 3600, board: web.fromIndex!, alight: web.toIndex!,
            passes: web.intermediateStops.map { Pass($0, feed: feed) }, alerts: [], isTightChange: web.tightChange,
            alternatives: [])
    }
}

extension Ride.Alternative {
    init(_ web: WebAlternative, walkAfter: TimeInterval) {
        self.init(
            run: RunID(feed: web.feedId, trip: web.tripId, serviceDate: web.serviceDate!),
            line: Line(web.route, feed: web.feedId, mode: Mode(rawValue: web.mode)!), headsign: web.headsign,
            trainNumber: web.tripShortName, from: LegEnd(web.from), to: LegEnd(web.to),
            departure: RunTime(best: ServiceTime(web: web.departure)), arrival: RunTime(best: ServiceTime(web: web.arrival)),
            state: .timetable, knownAt: ServiceTime(web: web.departure).instant - 3600, board: web.fromIndex!,
            alight: web.toIndex!, walkAfter: walkAfter, keepsConnections: web.keepsConnections)
    }
}

extension Trip {
    init(_ web: WebTrip, routes: [String: WebRoute]) {
        let route = routes[web.tripId] ?? WebRoute(routeId: "", agencyName: nil, shortName: nil, longName: nil)
        self.init(
            run: RunID(feed: web.feedId, trip: web.tripId, serviceDate: web.serviceDate),
            line: Line(route, feed: web.feedId, mode: .bus), headsign: web.headsign,
            calls: web.stops.map { call in
                let state = RunState(web: call.isSkipped ? "canceled" : call.realtimeState)
                return Call(
                    stop: Stop(call, feed: web.feedId), arrival: RunTime(best: ServiceTime(web: call.arrival)),
                    departure: RunTime(best: ServiceTime(web: call.departure)), state: state)
            }, path: [Coordinate](web.geometry), state: RunState(web: web.realtimeState), alerts: [], receivedAt: .distantPast)
    }
}
