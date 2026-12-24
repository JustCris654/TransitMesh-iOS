import Domain
import Foundation
import SwiftProtobuf
import os

extension Journey {
    func question(
        of left: [Int], from request: JourneyRequest, alternatives: Bool, at now: Date
    ) -> Transitmesh_V1_RefreshItineraryRequest {
        .with {
            $0.rides = left.compactMap { index in
                guard let ride = legs[index].ride else { return nil }
                let walks = legs[(index + 1)...].prefix { $0.ride == nil }
                return .with {
                    $0.feedID = ride.run.feed
                    $0.tripID = ride.run.trip
                    $0.serviceDate = ride.run.serviceDate
                    $0.fromIndex = UInt32(clamping: ride.board)
                    $0.toIndex = UInt32(clamping: ride.alight)
                    $0.walkAfterS = UInt32(clamping: Int(walks.map(\.duration).reduce(0, +)))
                    if case .stop(let stop) = legs[index].from.kind { $0.fromStopID = stop.stop }
                    if case .stop(let stop) = legs[index].to.kind { $0.toStopID = stop.stop }
                }
            }
            // Never empty, which would say that the traveller is on board: the app does not know it, and somebody who
            // waits for a late vehicle needs the other departures. What leaves more than an hour before the journey is
            // no choice, and the server would look at all of it.
            var earliest = max(now, departure.instant - 3600)
            if case .departure(let asked) = request.time { earliest = max(earliest, asked) }
            $0.readyAt = canBeAtStop(of: left[0], leaving: earliest).formatted(.iso8601)
            $0.alternatives = alternatives
            $0.avoidModes = request.options.avoidedWire
            $0.walkSpeedMps = request.options.pace.metresPerSecond
        }
    }
}

extension JourneyNews.Answer {
    /// An answer that breaks the contract counts as none, so that it does not take the other rides away.
    init(_ wire: Transitmesh_V1_RideUpdate, of ride: Ride) {
        do {
            switch wire.state {
            case .scheduled: self = .ride(try RideNews(wire, .timetable, of: ride))
            case .live: self = .ride(try RideNews(wire, .live, of: ride))
            case .canceled: self = .ride(try RideNews(wire, .canceled, of: ride))
            case .unknown: self = .unknown
            case .unavailable: self = .unanswered
            case .unspecified, .UNRECOGNIZED: throw BackendError.broken("ride state \(wire.state.rawValue)")
            }
        } catch {
            log.error("no news of a ride: \(String(describing: error), privacy: .public)")
            self = .unanswered
        }
    }
}

extension RideNews {
    fileprivate init(_ wire: Transitmesh_V1_RideUpdate, _ state: Ride.State, of ride: Ride) throws {
        guard wire.stops.count == ride.alight - ride.board + 1 else { throw BackendError.broken("other stops of a ride") }
        let stops = try wire.stops.map { try Stop($0, feed: ride.run.feed) }
        func scheduled(_ time: String, same: ServiceTime) throws -> ServiceTime? {
            state == .live ? try time.orNil.map(ServiceTime.init(rfc3339:)) : same
        }
        self.init(
            // The backend looks at the two ends only. In Rome the last stop never has a prediction, and the first one is
            // often on time to the second. Behind the vehicle all the predictions of a ride can be gone.
            state: state == .timetable && (wire.hasVehicle || stops.contains { $0.state.isLive }) ? .live : state,
            scheduledDeparture: try scheduled(wire.scheduledDeparture, same: stops[0].departure),
            scheduledArrival: try scheduled(wire.scheduledArrival, same: stops[stops.count - 1].arrival), stops: stops,
            alerts: kept(wire.alerts, Alert.init),
            change: wire.hasChange
                ? Change(spare: TimeInterval(wire.change.spareS), isTight: wire.change.verdict == .tight) : nil,
            alternatives: kept(wire.alternatives, Ride.Alternative.init))
    }
}

extension RideNews.Stop {
    fileprivate init(_ wire: Transitmesh_V1_StopUpdate, feed: String) throws {
        let arrival = try ServiceTime(rfc3339: wire.arrival)
        self.init(
            arrival: arrival, departure: try wire.departure.orNil.map(ServiceTime.init(rfc3339:)) ?? arrival,
            state: RunState(wire.realtimeState),
            newPlatform: wire.name.orNil.map {
                LegEnd.Platform(stop: StopID(feed: feed, stop: wire.stopID), name: $0, code: wire.code.orNil)
            })
    }
}
