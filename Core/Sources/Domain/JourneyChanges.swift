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
            /// The vehicle has left while the app did not look, about when the traveller was there. They know whether they
            /// are on it: say what to do in both cases, with `next(insteadOfRideAt:at:)`.
            case unsure
        }

        /// The position in `legs` of the ride to get on.
        public var ride: Int
        /// Seconds from the arrival of one ride to the departure of the other. Negative when that leaves first.
        public var available: TimeInterval
        /// Seconds on foot, a part of those available.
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
            let available = departure(of: ride).instant.timeIntervalSince(legs[before].arrival.best.instant)
            let walking = legs[before + 1..<ride].map(\.duration).reduce(0, +)
            let canTake = [before, ride].allSatisfy { legs[$0].ride?.refusal == nil }
            return Change(
                ride: ride, available: available, walking: walking,
                verdict: canTake ? verdict(on: ride, spare: available - walking) : nil)
        }
    }

    /// The first one on the way. `nil`: as far as is known the journey can be made.
    public var obstacle: Obstacle? {
        for index in rides {
            if let reason = problem(ofRideAt: index) { return Obstacle(ride: index, reason: reason) }
        }
        return nil
    }

    func problem(ofRideAt index: Int) -> Obstacle.Reason? {
        legs[index].ride?.refusal ?? (isMissed(index) ? .missed : nil)
    }

    private func verdict(on index: Int, spare: TimeInterval) -> Change.Verdict {
        if isMissed(index) { return .lost }
        if let left = legs[index].ride?.leftBetween, readyAt(index).instant > left.lowerBound { return .unsure }
        // With five minutes to spare the backend never calls a change tight: what it said was about other times.
        return spare < 60 || (legs[index].ride?.isTightChange == true && spare < 300) ? .tight : .safe
    }

    private func isMissed(_ index: Int) -> Bool {
        let last = legs[index].ride?.leftBetween?.upperBound ?? departure(of: index).instant
        // The way to the first ride is planned without a second to spare, and predictions move by some.
        return readyAt(index).instant > last + (index == rides.first ? 60 : 0)
    }

    private func departure(of index: Int) -> ServiceTime { legs[index].departure.best }

    /// When the traveller is at the stop where a ride starts.
    func readyAt(_ index: Int) -> ServiceTime {
        index == 0 ? departure : legs[index - 1].arrival.best
    }

    /// What to take when the ride at `index` of `legs` is missed or cannot be taken: for an `obstacle`, and to say what a
    /// change risks. `nil` when no other departure is known.
    ///
    /// Of what still leaves after the ride, or after the traveller is there when the ride cannot be taken, the one that
    /// is first at the next stop: a slow one can leave before it.
    public func next(insteadOfRideAt index: Int, at now: Date) -> Ride.Alternative? {
        guard let ride = legs[index].ride else { return nil }
        return ride.alternatives(at: now).filter {
            $0.departure >= readyAt(index) && (ride.refusal != nil || $0.departure > departure(of: index))
        }.min { $0.arrival.instant + $0.walkAfter < $1.arrival.instant + $1.walkAfter }
    }
}

extension Ride {
    /// Why nobody can take this ride, whatever comes before it.
    var refusal: Journey.Obstacle.Reason? {
        switch state {
        case .canceled: .canceled
        case .unknown: .unknown
        case .timetable, .live, .unanswered: skipsStart ? .startSkipped : skipsEnd ? .endSkipped : nil
        }
    }
}
