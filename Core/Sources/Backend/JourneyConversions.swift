import Domain
import Foundation
import SwiftProtobuf

extension JourneyRequest {
    var wire: Transitmesh_V1_PlanRequest {
        .with {
            $0.from = origin.wire
            $0.to = destination.wire
            if let originPlace { $0.fromPlace = originPlace.wire }
            if let destinationPlace { $0.toPlace = destinationPlace.wire }
            switch time {
            case .now: break
            case .departure(let date): $0.departure = date.formatted(.iso8601)
            case .arrival(let date):
                $0.departure = date.formatted(.iso8601)
                $0.arriveBy = true
            }
            // The most that the backend gives.
            $0.maxItineraries = UInt32(JourneyPlan.most)
            if let window { $0.searchWindowS = UInt32(clamping: window) }
            $0.maxAccessM = UInt32(clamping: options.maxWalk)
            $0.sharingModes = Mode.shared.filter(options.shared.contains).map(\.wire)
            $0.avoidModes = options.avoidedWire
            if let maxChanges = options.maxChanges { $0.maxTransfers = UInt32(clamping: maxChanges) }
            $0.walkSpeedMps = options.pace.metresPerSecond
            if let own = options.own { $0.ownVehicle = own.wire(for: own.uses) }
            $0.legAlternatives = true
            $0.walkSteps = true
            if let onBoard {
                $0.onBoard = .with {
                    $0.feedID = onBoard.run.feed
                    $0.tripID = onBoard.run.trip
                    $0.serviceDate = onBoard.run.serviceDate
                    $0.nextIndex = UInt32(clamping: onBoard.nextStop)
                }
            }
        }
    }
}

extension JourneyOptions {
    var avoidedWire: [Transitmesh_V1_Mode] { Mode.transit.filter(avoided.contains).map(\.wire) }
}

extension Array where Element == Transitmesh_V1_PlanWarning {
    fileprivate var silent: [String] { filter { $0.code == .graphUnavailable }.compactMap(\.feedID.orNil) }
    fileprivate var expired: [String] { filter { $0.code == .graphOutOfRange }.compactMap(\.feedID.orNil) }
}

extension JourneyPlan {
    init(_ wire: Transitmesh_V1_PlanResponse, to request: JourneyRequest) throws {
        let now = Date()
        self.init(
            journeys: try answered(wire.itineraries) { try Journey($0, receivedAt: now) },
            silentFeeds: wire.warnings.silent, expiredFeeds: wire.warnings.expired, receivedAt: now,
            side: request.time.isArrival ? .earlier : .later)
    }
}

extension RoundTripPlan {
    init(_ wire: Transitmesh_V1_PlanRoundTripResponse, to request: JourneyRequest, minimumMinutes: Int) throws {
        let now = Date.now
        let groups = try answered(wire.groups) { group in
            let outbound = try Journey(group.outbound, receivedAt: now)
            let returns = try answered(group.returns) { try Journey($0, receivedAt: now) }
            let visit = try required(
                Visit(outbound: outbound, from: request, minimumMinutes: minimumMinutes, returns: returns),
                "compatible return")
            return Group(outbound: outbound, visit: visit)
        }
        self.init(
            groups: groups, outboundFound: wire.outboundFound, silentFeeds: wire.warnings.silent,
            expiredFeeds: wire.warnings.expired, isIncomplete: wire.warnings.contains { $0.feedID.isEmpty }, receivedAt: now)
    }
}

extension Journey {
    init(_ wire: Transitmesh_V1_Itinerary, receivedAt: Date) throws {
        guard !wire.legs.isEmpty else { throw BackendError.broken("journey without legs") }
        let use = OwnVehicle.Use(wire.vehicleUse)
        guard use != nil || wire.vehicleUse == .unspecified else { throw BackendError.broken("use \(wire.vehicleUse.rawValue)") }
        self.init(
            legs: try wire.legs.indices.map { index in
                // Only the ride on a shared vehicle names its system: the walks to and from a station take it from there.
                func system(at index: Int) -> String? {
                    wire.legs.indices.contains(index) && wire.legs[index].hasRental ? wire.legs[index].rental.systemID : nil
                }
                let own = system(at: index)
                return try Leg(
                    wire.legs[index], receivedAt: receivedAt, fromSystem: own ?? system(at: index - 1),
                    toSystem: own ?? system(at: index + 1))
            }, use: use)
    }
}

extension Leg {
    fileprivate init(_ wire: Transitmesh_V1_Leg, receivedAt: Date, fromSystem: String?, toSystem: String?) throws {
        let path = [Coordinate](polyline: wire.geometry.points)
        let kind: Kind =
            if wire.hasOwnVehicle {
                .own(try OwnRide(wire, points: path.count))
            } else if wire.hasRental {
                .shared(try Rental(wire.rental))
            } else if wire.mode == .walk {
                .walk(wire.steps.map(WalkStep.init))
            } else {
                .ride(try Ride(wire, receivedAt: receivedAt))
            }

        let state: Ride.State? = if case .ride(let ride) = kind { ride.state } else { nil }
        guard wire.hasFrom, wire.hasTo else { throw BackendError.broken("leg without ends") }
        self.init(
            kind: kind, from: try LegEnd(wire.from, system: fromSystem), to: try LegEnd(wire.to, system: toSystem),
            departure: try RunTime(wire.departure, scheduled: wire.scheduledDeparture, state),
            arrival: try RunTime(wire.arrival, scheduled: wire.scheduledArrival, state), distance: Int(wire.distanceM),
            path: path)
    }
}

extension RunTime {
    /// Of a ride with this `state`, `nil` for any other leg. Without real-time data the backend leaves out the time of the
    /// timetable: it is the same.
    fileprivate init(_ best: String, scheduled: String, _ state: Ride.State?) throws {
        let best = try ServiceTime(rfc3339: best)
        self.init(
            best: best, scheduled: try scheduled.orNil.map(ServiceTime.init(rfc3339:)) ?? (state == .timetable ? best : nil))
    }
}

extension WalkStep {
    /// The contract can get new values: an unknown one goes on along the way.
    init(_ wire: Transitmesh_V1_WalkStep) {
        self.init(
            action: Action(wire.maneuver), direction: Direction(wire.direction), way: Way(wire.way), name: wire.name.orNil,
            isNameOfStreetAlongside: wire.nameSource == .streetAlongside, crossedStreet: wire.crossedStreet.orNil,
            hasTrafficLights: wire.trafficLights, start: Int(wire.startIndex), distance: Int(wire.distanceM))
    }
}

extension WalkStep.Action {
    fileprivate init(_ wire: Transitmesh_V1_WalkStep.Maneuver) {
        switch wire {
        case .depart: self = .depart
        case .turn: self = .turn
        case .continue, .unspecified, .UNRECOGNIZED: self = .carryOn
        case .cross: self = .cross
        case .roundabout: self = .roundabout
        case .stairs: self = .stairs
        case .elevator: self = .elevator
        case .bridge: self = .bridge
        case .underpass: self = .underpass
        case .arrive: self = .arrive
        }
    }
}

extension WalkStep.Direction {
    fileprivate init?(_ wire: Transitmesh_V1_WalkStep.Direction) {
        switch wire {
        case .straight: self = .straight
        case .slightLeft: self = .slightLeft
        case .left: self = .left
        case .sharpLeft: self = .sharpLeft
        case .slightRight: self = .slightRight
        case .right: self = .right
        case .sharpRight: self = .sharpRight
        case .unspecified, .UNRECOGNIZED: return nil
        }
    }
}

extension WalkStep.Way {
    fileprivate init?(_ wire: Transitmesh_V1_WalkStep.WayKind) {
        switch wire {
        case .street: self = .street
        case .pedestrianStreet: self = .pedestrianStreet
        case .square: self = .square
        case .footway: self = .footway
        case .cycleway: self = .cycleway
        case .path: self = .path
        case .steps: self = .steps
        case .unspecified, .UNRECOGNIZED: return nil
        }
    }
}

extension LegEnd {
    fileprivate init(_ wire: Transitmesh_V1_Place, system: String?) throws {
        let kind: Kind =
            if wire.hasParking {
                .parking(Parking(wire.parking))
            } else if wire.hasStopID {
                .stop(StopID(feed: wire.feedID, stop: wire.stopID))
            } else if wire.hasStationID {
                .station(SharingStation.ID(system: try required(system, "system of the station"), station: wire.stationID))
            } else if ["Origin", "Destination"].contains(wire.name) {
                .requested
            } else {
                .street
            }
        self.init(kind: kind, name: wire.name, coordinate: try Coordinate(lat: wire.lat, lon: wire.lon))
    }
}

extension Ride {
    fileprivate init(_ wire: Transitmesh_V1_Leg, receivedAt: Date) throws {
        guard wire.hasRoute, wire.hasFromIndex, wire.hasToIndex else {
            throw BackendError.broken("ride without route or positions")
        }
        self.init(
            run: RunID(
                feed: try required(wire.feedID.orNil, "feed"), trip: try required(wire.tripID.orNil, "trip"),
                serviceDate: try required(wire.serviceDate.orNil, "service date")),
            line: try Line(wire.route), headsign: wire.headsign.destination,
            trainNumber: wire.tripShortName.orNil, state: State(RunState(wire.realtimeState)), knownAt: receivedAt,
            board: Int(wire.fromIndex), alight: Int(wire.toIndex),
            passes: try wire.intermediateStops.map { try Pass($0, feed: wire.feedID) }, alerts: kept(wire.alerts, Alert.init),
            isTightChange: wire.tightChange, alternatives: kept(wire.alternatives) { try Alternative($0, knownAt: receivedAt) })
        takesBicycles = wire.bicycles
    }
}

extension Ride.Pass {
    fileprivate init(_ wire: Transitmesh_V1_StopCall, feed: String) throws {
        self.init(
            stop: Stop(
                id: StopID(feed: feed, stop: wire.stopID), name: wire.name,
                coordinate: try Coordinate(lat: wire.lat, lon: wire.lon)),
            arrival: try ServiceTime(rfc3339: wire.arrival), departure: try ServiceTime(rfc3339: wire.departure),
            isSkipped: wire.realtimeState == .canceled)
    }
}

extension Ride.Alternative {
    init(_ wire: Transitmesh_V1_LegAlternative, knownAt: Date) throws {
        guard wire.hasRoute, wire.hasFrom, wire.hasTo else { throw BackendError.broken("alternative without route or ends") }
        let state = Ride.State(RunState(wire.realtimeState))
        self.init(
            run: RunID(
                feed: wire.route.feedID, trip: wire.tripID, serviceDate: try required(wire.serviceDate.orNil, "service date")),
            line: try Line(wire.route), headsign: wire.headsign.destination, trainNumber: wire.tripShortName.orNil,
            from: try LegEnd(wire.from, system: nil), to: try LegEnd(wire.to, system: nil),
            departure: try RunTime(wire.departure, scheduled: wire.scheduledDeparture, state),
            arrival: try RunTime(wire.arrival, scheduled: wire.scheduledArrival, state), state: state, knownAt: knownAt,
            board: Int(wire.fromIndex), alight: Int(wire.toIndex),
            walkBefore: wire.hasWalkBeforeS ? TimeInterval(wire.walkBeforeS) : nil,
            walkAfter: TimeInterval(try required(wire.hasWalkAfterS ? wire.walkAfterS : nil, "walk after")),
            keepsConnections: wire.keepsConnections)
    }
}
