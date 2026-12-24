import Foundation

extension Journey {
    /// From one ride by public transport to the next one.
    public struct Change: Hashable, Sendable {
        public enum Verdict: Hashable, Sendable {
            case safe
            /// Less than a minute to spare, or little and the next departure arrives much later.
            case tight
            /// The vehicle leaves before the traveller is there.
            case lost
            /// The vehicle is gone, and may have left before the traveller was there, also when the change looked safe or
            /// lost before: see `maybeMissedRide`.
            case unsure
        }

        /// The position in `legs` of the ride to get on.
        public var ride: Int
        /// Seconds from the arrival of one ride to the departure of the other. Negative when that leaves first.
        public var available: TimeInterval
        /// Seconds to the stop of the other ride, a part of those available: on foot, and before that at another stop where
        /// the traveller has waited.
        public var walking: TimeInterval
        /// `nil` when one of the two rides cannot be taken: see `obstacle`.
        public var verdict: Verdict?

        public var spare: TimeInterval { available - walking }
    }

    /// Why a journey cannot be made any more.
    public struct Obstacle: Hashable, Sendable {
        public enum Reason: Hashable, Sendable {
            case canceled
            /// The feed does not have the run any more.
            case unknown
            /// The vehicle does not stop where the traveller gets on, or off.
            case startSkipped, endSkipped
            /// The ride leaves before the traveller is there.
            case missed
        }

        /// The position in `legs` of the ride where the journey breaks.
        public var ride: Int
        public var reason: Reason
    }

    /// One less than the rides by public transport. A shared vehicle is not a change. For what to take when one is missed
    /// see `next(insteadOfRideAt:at:)`.
    public var changes: [Change] {
        zip(rides, rides.dropFirst()).map { before, ride in
            let arrival = legs[before].arrival.best.instant
            let available = departure(of: ride).instant.timeIntervalSince(arrival)
            let walking = readyAt(ride).instant.timeIntervalSince(arrival)
            let canTake = [before, ride].allSatisfy { legs[$0].ride?.refusal == nil }
            return Change(
                ride: ride, available: available, walking: walking,
                verdict: canTake ? verdict(on: ride) : nil)
        }
    }

    /// The first one on the way. `nil`: as far as is known the journey can be made.
    public var obstacle: Obstacle? {
        for index in rides {
            if let reason = problem(ofRideAt: index) { return Obstacle(ride: index, reason: reason) }
        }
        return nil
    }

    /// The position in `legs` of a ride that the traveller may have missed: its vehicle is gone, and left about when they
    /// got to the stop, or nobody knows when one of the two was there. Only they know whether they are on it, so say so with
    /// both answers: `arrival` is the one of who is, `next(insteadOfRideAt:at:)` is for who is not.
    ///
    /// For every ride, the first one too, which no change tells of. Of several the last one, before an `obstacle`.
    public var maybeMissedRide: Int? {
        let end = obstacle?.ride ?? legs.count
        return rides.last { $0 < end && verdict(on: $0) == .unsure }
    }

    func problem(ofRideAt index: Int) -> Obstacle.Reason? {
        legs[index].ride?.refusal ?? (verdict(on: index) == .lost ? .missed : nil)
    }

    /// Whether the traveller gets on a ride. For every ride, also for one that is no change.
    private func verdict(on index: Int) -> Change.Verdict {
        let spare = departure(of: index).instant.timeIntervalSince(readyAt(index).instant)
        // The way to the first ride is planned without a second to spare, and predictions move by some.
        let least: TimeInterval = index == rides.first ? -60 : 0
        if legs[index].ride?.isGone == true {
            let doubt = doubt(on: index)
            return spare <= -doubt ? .lost : spare < least + doubt ? .unsure : .safe
        }
        if spare < least { return .lost }
        // With five minutes to spare the backend never calls a change tight: what it said was about other times.
        return spare < 60 || (legs[index].ride?.isTightChange == true && spare < 300) ? .tight : .safe
    }

    /// By how many seconds the time to spare for a vehicle that is gone can be wrong. A minute, because of 227 stops in Rome
    /// and Venice 217 were passed less than that before or after the time that is known here. And a third of the time that a
    /// prediction looked ahead, when no answer has confirmed it since: 19 predictions of 20 were better. So it is endless
    /// for a stop that nobody has ever predicted.
    private func doubt(on index: Int) -> TimeInterval {
        func foresight(_ time: RunTime, knownAt: Date?) -> TimeInterval {
            knownAt.map { max(0, time.best.instant.timeIntervalSince($0)) } ?? 0
        }
        let before = rides.last { $0 < index }.map { foresight(legs[$0].arrival, knownAt: legs[$0].ride?.arrivalKnownAt) } ?? 0
        return 60 + (before + foresight(legs[index].departure, knownAt: legs[index].ride?.departureKnownAt)) / 3
    }

    private func departure(of index: Int) -> ServiceTime { legs[index].departure.best }

    /// When the traveller is at the stop where a ride starts.
    func readyAt(_ index: Int) -> ServiceTime {
        index == 0 ? departure : legs[index - 1].arrival.best
    }

    /// The other departures that the traveller can still take instead of the ride at `index` of `legs`, by departure. For
    /// `taking(_:forRideAt:trip:at:)`, or `search(fromRideAt:toCatch:of:at:)` when it does not keep the connections.
    public func alternatives(forRideAt index: Int, at now: Date) -> [Ride.Alternative] {
        guard let ride = legs[index].ride else { return [] }
        let before = rides.last { $0 < index }.map { legs[$0].arrival.best.instant }
        // For another arrival of the ride before the backend did not look. For this one the traveller is there in time, at
        // another platform too, which the way to this one does not tell.
        let isAsked = before == ride.alternativesAfter
        let ready = before != nil && isAsked ? .distantPast : canBeAtStop(of: index, leaving: now)
        let next = rides.first { $0 > index }
        return ride.alternatives.filter {
            $0.state != .canceled && $0.departure.best.instant > now && $0.departure.best.instant >= ready
        }.map {
            var alternative = $0
            let end = alternative.end.instant
            let isInTime = next.map { legs[$0].ride?.refusal == nil && end <= departure(of: $0).instant } ?? true
            alternative.keepsConnections = alternative.keepsConnections && isAsked && isInTime
            return alternative
        }
    }

    /// What to take when the ride at `index` of `legs` is missed or cannot be taken: for an `obstacle`, and to say what a
    /// change risks. `nil` when no other departure is known.
    ///
    /// Of what the traveller can take after the ride, or at all when that cannot be taken, the one that is first at the
    /// next stop: a slow one can leave before it.
    public func next(insteadOfRideAt index: Int, at now: Date) -> Ride.Alternative? {
        let isRefused = legs[index].ride?.refusal != nil
        return alternatives(forRideAt: index, at: now).filter { isRefused || $0.departure.best > departure(of: index) }
            .min { $0.end < $1.end }
    }

    /// When the traveller arrives with `alternative` instead of the ride at `index` of `legs`: what a missed ride costs.
    ///
    /// Each ride after it that leaves too early gives way to the first departure that is known for it, with a minute for the
    /// change: with less the server offers none. `nil` when there is no departure: only a search can tell.
    public func arrival(with alternative: Ride.Alternative, insteadOfRideAt index: Int) -> ServiceTime? {
        var end = alternative.end
        for next in rides where next > index {
            guard let ride = legs[next].ride else { continue }
            if ride.refusal == nil, departure(of: next).instant >= end.instant {
                end = legs[(rides.first { $0 > next } ?? legs.count) - 1].arrival.best
            } else {
                let later = ride.alternatives.filter {
                    $0.state != .canceled && $0.departure.best.instant >= end.instant + 60
                }
                guard let first = later.min(by: { $0.end < $1.end }) else { return nil }
                end = first.end
            }
        }
        return end
    }
}

extension Ride.Alternative {
    /// When the traveller is at the stop of the next ride, or at the destination.
    fileprivate var end: ServiceTime {
        ServiceTime(instant: arrival.best.instant + walkAfter, offset: arrival.best.offset)
    }
}

extension Ride {
    /// Why nobody can take this ride, whatever comes before it.
    public var refusal: Journey.Obstacle.Reason? {
        switch state {
        case .canceled: .canceled
        case .unknown: .unknown
        case .timetable, .live, .unanswered: skipsStart ? .startSkipped : skipsEnd ? .endSkipped : nil
        }
    }
}
