import Domain
import Foundation
import SwiftProtobuf

extension JourneyRequest {
    var wire: Transitmesh_V1_PlanRequest {
        .with {
            $0.from = origin.wire
            $0.to = destination.wire
            switch time {
            case .now: break
            case .departure(let date): $0.departure = date.formatted(.iso8601)
            case .arrival(let date):
                $0.departure = date.formatted(.iso8601)
                $0.arriveBy = true
            }
            // The most that the backend gives.
            $0.maxItineraries = 5
            $0.maxAccessM = UInt32(clamping: options.maxWalk)
            $0.sharingModes = Mode.shared.filter(options.shared.contains).map(\.wire)
            $0.avoidModes = Mode.transit.filter(options.avoided.contains).map(\.wire)
            if let maxChanges = options.maxChanges { $0.maxTransfers = UInt32(clamping: maxChanges) }
            $0.walkSpeedMps = options.pace.metresPerSecond
            $0.legAlternatives = true
        }
    }
}

extension JourneyPlan {
    init(_ wire: Transitmesh_V1_PlanResponse) throws {
        self.init(
            journeys: try answered(wire.itineraries, Journey.init),
            silentFeeds: wire.warnings.filter { $0.code == .graphUnavailable }.compactMap(\.feedID.orNil),
            expiredFeeds: wire.warnings.filter { $0.code == .graphOutOfRange }.compactMap(\.feedID.orNil), receivedAt: Date())
    }
}

extension Journey {
    init(_ wire: Transitmesh_V1_Itinerary) throws {
        guard !wire.legs.isEmpty else { throw BackendError.broken("journey without legs") }
        self.init(
            departure: try ServiceTime(rfc3339: wire.departure), arrival: try ServiceTime(rfc3339: wire.arrival),
            changes: Int(wire.transfers), walk: Int(wire.walkDistanceM),
            legs: try wire.legs.indices.map { index in
                // Only the ride on a shared vehicle names its system: the walks to and from a station take it from there.
                func system(at index: Int) -> String? {
                    wire.legs.indices.contains(index) && wire.legs[index].hasRental ? wire.legs[index].rental.systemID : nil
                }
                let own = system(at: index)
                return try Leg(
                    wire.legs[index], fromSystem: own ?? system(at: index - 1), toSystem: own ?? system(at: index + 1))
            })
    }
}

extension Leg {
    fileprivate init(_ wire: Transitmesh_V1_Leg, fromSystem: String?, toSystem: String?) throws {
        let kind: Kind =
            if wire.hasRental {
                .shared(try Rental(wire.rental))
            } else if wire.mode == .walk {
                .walk
            } else {
                .ride(try Ride(wire))
            }

        func time(_ best: String, scheduled: String) throws -> RunTime {
            let best = try ServiceTime(rfc3339: best)
            // Without real-time data the backend leaves out the time of the timetable: it is the same.
            let same = if case .ride(let ride) = kind { ride.state == .timetable } else { false }
            return RunTime(best: best, scheduled: try scheduled.orNil.map(ServiceTime.init(rfc3339:)) ?? (same ? best : nil))
        }
        guard wire.hasFrom, wire.hasTo else { throw BackendError.broken("leg without ends") }
        self.init(
            kind: kind, from: try LegEnd(wire.from, system: fromSystem), to: try LegEnd(wire.to, system: toSystem),
            departure: try time(wire.departure, scheduled: wire.scheduledDeparture),
            arrival: try time(wire.arrival, scheduled: wire.scheduledArrival), distance: Int(wire.distanceM),
            path: try [Coordinate](polyline: wire.geometry.points))
    }
}

extension LegEnd {
    fileprivate init(_ wire: Transitmesh_V1_Place, system: String?) throws {
        let kind: Kind =
            if wire.hasStopID {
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
    fileprivate init(_ wire: Transitmesh_V1_Leg) throws {
        guard wire.hasRoute else { throw BackendError.broken("ride without route") }
        self.init(
            run: RunID(
                feed: try required(wire.feedID.orNil, "feed"), trip: try required(wire.tripID.orNil, "trip"),
                serviceDate: try required(wire.serviceDate.orNil, "service date")),
            line: try Line(wire.route), headsign: wire.headsign.orNil,
            // The contract does not have it yet for a journey.
            trainNumber: nil, state: RunState(wire.realtimeState),
            passes: try wire.intermediateStops.map { try Pass($0, feed: wire.feedID) }, alerts: kept(wire.alerts, Alert.init),
            isTightChange: wire.tightChange, alternatives: kept(wire.alternatives, Alternative.init))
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
    fileprivate init(_ wire: Transitmesh_V1_LegAlternative) throws {
        guard wire.hasRoute, wire.hasFrom, wire.hasTo else { throw BackendError.broken("alternative without route or ends") }
        self.init(
            run: RunID(
                feed: wire.route.feedID, trip: wire.tripID, serviceDate: try required(wire.serviceDate.orNil, "service date")),
            line: try Line(wire.route), headsign: wire.headsign.orNil, trainNumber: nil,
            from: try LegEnd(wire.from, system: nil), to: try LegEnd(wire.to, system: nil),
            departure: try ServiceTime(rfc3339: wire.departure), arrival: try ServiceTime(rfc3339: wire.arrival),
            keepsConnections: wire.keepsConnections)
    }
}
