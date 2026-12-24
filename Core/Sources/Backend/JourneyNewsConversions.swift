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
                // Before the next ride, or the end.
                let last = (legs[(index + 1)...].firstIndex { $0.ride != nil } ?? legs.count) - 1
                let walk = legs[last].arrival.best.instant.timeIntervalSince(legs[index].arrival.best.instant)
                return .with {
                    $0.feedID = ride.run.feed
                    $0.tripID = ride.run.trip
                    $0.serviceDate = ride.run.serviceDate
                    $0.fromIndex = UInt32(clamping: ride.board)
                    $0.toIndex = UInt32(clamping: ride.alight)
                    $0.walkAfterS = UInt32(clamping: Int(walk.rounded()))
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
            $0.to = request.destination.wire
            if let place = request.destinationPlace { $0.toPlace = place.wire }
            $0.alternatives = alternatives
            $0.avoidModes = request.options.avoidedWire
            $0.walkSpeedMps = request.options.pace.metresPerSecond
        }
    }
}

extension JourneyNews {
    /// `left`: the rides of `journey` that were asked for, by their positions in `legs`.
    init(
        _ wire: Transitmesh_V1_RefreshItineraryResponse, of left: [Int], in journey: Journey, alternatives: Bool, at now: Date
    ) throws {
        guard wire.rides.count == left.count else { throw BackendError.broken("other rides than those asked") }
        self.init(rides: [:], askedAt: now, hasAlternatives: alternatives)
        // Of the ride before, as the backend knows it.
        var arrival: Date?
        for (index, wire) in zip(left, wire.rides) {
            guard let ride = journey.legs[index].ride else { continue }
            // The backend counts the walk to another departure from where the traveller is on the way to the stop of the ride:
            // there for the first one, and for the others as far as they have come since the ride before has ended.
            let way = journey.durationOfWay(to: index)
            let walked = index == left[0] ? way : min(way, max(0, now.timeIntervalSince(arrival ?? now)))
            let answer = Answer(wire, of: ride, walked: walked, at: now)
            rides[ride.id] = answer
            arrival = if case .ride(let news) = answer { news.stops.last?.arrival.instant } else { nil }
        }
    }
}

extension JourneyNews.Answer {
    /// An answer that breaks the contract counts as none, so that it does not take the other rides away.
    fileprivate init(_ wire: Transitmesh_V1_RideUpdate, of ride: Ride, walked: TimeInterval, at now: Date) {
        do {
            switch wire.state {
            case .scheduled: self = .ride(try RideNews(wire, .timetable, of: ride, walked: walked, at: now))
            case .live: self = .ride(try RideNews(wire, .live, of: ride, walked: walked, at: now))
            case .canceled: self = .ride(try RideNews(wire, .canceled, of: ride, walked: walked, at: now))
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
    fileprivate init(
        _ wire: Transitmesh_V1_RideUpdate, _ state: Ride.State, of ride: Ride, walked: TimeInterval, at now: Date
    ) throws {
        guard wire.stops.count == ride.alight - ride.board + 1 else { throw BackendError.broken("other stops of a ride") }
        let stops = try wire.stops.map { try Stop($0, feed: ride.run.feed) }
        func scheduled(_ time: String, same: ServiceTime) throws -> ServiceTime? {
            state == .live ? try time.orNil.map(ServiceTime.init(rfc3339:)) : same
        }
        self.init(
            state: state, scheduledDeparture: try scheduled(wire.scheduledDeparture, same: stops[0].departure),
            scheduledArrival: try scheduled(wire.scheduledArrival, same: stops[stops.count - 1].arrival), stops: stops,
            vehicle: wire.hasVehicle ? kept([wire.vehicle], Vehicle.init).first : nil, alerts: kept(wire.alerts, Alert.init),
            change: wire.hasChange
                ? Change(spare: TimeInterval(wire.change.spareS), isTight: wire.change.verdict == .tight) : nil,
            alternatives: kept(wire.alternatives) {
                var alternative = try Ride.Alternative($0, knownAt: now)
                alternative.walkBefore = alternative.walkBefore.map { $0 + walked }
                return alternative
            })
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
