import Foundation

/// The planner ranks the complete trips and each group's returns. Sorting either as a one-way timetable would
/// lose its recommendation.
public struct RoundTripPlan: Sendable {
    public struct Group: Sendable {
        public var outbound: Journey
        public var visit: Visit

        package init(outbound: Journey, visit: Visit) {
            self.outbound = outbound
            self.visit = visit
        }
    }

    public var groups: [Group]
    public var outboundFound: Bool
    public var silentFeeds: [String]
    public var expiredFeeds: [String]
    /// A warning for a whole search, without the name of an operator.
    public var isIncomplete: Bool
    public var receivedAt: Date

    package init(
        groups: [Group], outboundFound: Bool, silentFeeds: [String], expiredFeeds: [String], isIncomplete: Bool, receivedAt: Date
    ) {
        self.groups = groups
        self.outboundFound = outboundFound
        self.silentFeeds = silentFeeds
        self.expiredFeeds = expiredFeeds
        self.isIncomplete = isIncomplete
        self.receivedAt = receivedAt
    }
}

/// What stays with the traveller after choosing an outbound journey, also when the guide finds a different way there.
public struct Visit: Hashable, Codable, Sendable {
    /// Matches the open page to the same visit restored from live guidance, even after a change of outbound ride.
    public private(set) var id = UUID()
    public let minimumMinutes: Int
    public var arrival: ServiceTime
    /// Once the guide sees the traveller arrive, later predictions must not move the start of the visit.
    public var hasArrived = false
    /// The order of preference, with the traveller's choice first. A delay can rule out even the last one.
    private var returns: [Journey]
    private let wayBack: JourneyRequest

    package init?(outbound: Journey, from request: JourneyRequest, minimumMinutes: Int, returns: [Journey]) {
        guard let arrival = outbound.arrival, minimumMinutes > 0 else { return nil }
        var back = JourneyRequest(origin: request.destination, destination: request.origin, options: request.options)
        (back.originPlace, back.destinationPlace) = (request.destinationPlace, request.originPlace)
        if let use = outbound.use {
            guard var own = request.options.own, own.uses.contains(use) else { return nil }
            if use == .park {
                guard let parked = outbound.legs.indices.lazy.compactMap({ outbound.parked(at: $0) }).first,
                    parked.mode == own.mode
                else { return nil }
                own.parked = parked
                own.uses = [.park]
            } else {
                own.uses.remove(.park)
            }
            back.options.own = own
        } else {
            // A bicycle left at home cannot appear at the destination.
            back.options.own = nil
        }
        self.minimumMinutes = minimumMinutes
        self.arrival = arrival
        wayBack = back
        self.returns = []
        self.returns = returns.filter(allows)
        guard !self.returns.isEmpty else { return nil }
    }

    /// The clock at the door, after the last walk and before the first one back. Compare instants before rounding:
    /// even a second short cannot count, including at a change of UTC offset.
    public var earliest: ServiceTime {
        var time = arrival
        time.instant += Double(minimumMinutes) * 60
        return time
    }

    public func request(at now: Date) -> JourneyRequest {
        var back = wayBack
        // The wire format carries whole seconds. A position from the guide can have fractions of a second.
        let start = max(now, earliest.instant).timeIntervalSince1970.rounded(.up)
        back.time = .departure(Date(timeIntervalSince1970: start))
        return back
    }

    private func allows(_ journey: Journey) -> Bool {
        journey.departure.instant >= earliest.instant && isCompatible(journey)
    }

    private func isCompatible(_ journey: Journey) -> Bool {
        guard journey.arrival != nil else { return false }
        guard let own = wayBack.options.own else { return journey.use == nil }
        guard let use = journey.use, own.uses.contains(use) else { return false }
        if let parked = own.parked {
            guard let leg = journey.legs.first(where: \.isOnOwnVehicle), leg.mode == parked.mode,
                leg.from.coordinate == parked.coordinate
            else { return false }
            switch leg.from.kind {
            case .parking(let parking): return parked.parkingID == nil || parked.parkingID == parking.id
            // The server omits parking details at a stop without a facility, or when the id is obsolete.
            case .street: return true
            case .requested, .stop, .station: return false
            }
        }
        return true
    }

    /// A walk home can start later without losing a connection.
    private func available(_ journey: Journey) -> Journey? {
        guard isCompatible(journey) else { return nil }
        if journey.departure.instant >= earliest.instant { return journey }
        return journey.moved(to: earliest.instant, exact: true)
    }

    public var choices: [Journey] { returns.compactMap(available) }

    /// A time can change while the confirmation is on screen. Select the current trip, if it is still possible.
    @discardableResult
    public mutating func choose(_ journey: Journey) -> Bool {
        guard let current = choices.first(where: { $0.id == journey.id }) else { return false }
        returns.removeAll { $0.id == current.id }
        returns.insert(current, at: 0)
        return true
    }

    /// Once the stay is over, only the ways home with no timetable can move with the clock.
    public func leavingNow(at now: Date) -> Visit? {
        guard now > earliest.instant else { return nil }
        var updated = self
        var moved = false
        for (index, journey) in returns.enumerated() {
            if let later = journey.moved(to: now) {
                updated.returns[index] = later
                moved = true
            }
        }
        return moved ? updated : nil
    }

    /// A ride on the way home can be cancelled or moved earlier. Check the first walk again after every update.
    public mutating func update(_ journey: Journey, with news: JourneyNews) {
        guard let index = returns.firstIndex(of: journey) else { return }
        returns[index] = journey.updated(with: news)
    }

    /// A search after the outbound has been fixed. Even with a parked vehicle, Plan includes journeys without it.
    /// Returns false if the answer cannot settle the search. Even then, retain departures that could become
    /// useful again if the delay clears, without losing a compatible choice already in hand.
    @discardableResult
    public mutating func replaceReturns(with plan: JourneyPlan, for request: JourneyRequest) -> Bool {
        let found = plan.journeys + plan.beyond
        var options = plan
        options.journeys = found.compactMap(available)
        if let best = options.shownFirst(for: request) {
            options.journeys.removeAll { $0.id == best.id }
            options.journeys.insert(best, at: 0)
        }
        // A search made during a delay starts later. Keep the earlier options out of sight in case the estimate
        // recovers. Never bring back a cancelled ride or an old version of a trip the server just updated.
        let known = Set(found.map(\.id))
        let cutoff = if case .departure(let start) = request.time { start } else { earliest.instant }
        let retry =
            options.journeys.isEmpty
            && (cutoff < earliest.instant || !plan.silentFeeds.isEmpty || !plan.expiredFeeds.isEmpty)
        let earlier = returns.filter {
            (retry || $0.departure.instant < cutoff) && !known.contains($0.id) && $0.departure.instant >= plan.receivedAt
        }
        // The estimate can have slipped again while this request was in flight. Its early answers then belong
        // with the hidden options too, using the fresh copy of each ride.
        let deferred = (earlier + found).filter {
            $0.departure.instant >= plan.receivedAt && $0.departure.instant < earliest.instant
                && !$0.rides.isEmpty && isCompatible($0)
        }
        // Keep the original preference and the last few departures before the new cutoff.
        let saved = deferred.prefix(1) + deferred.dropFirst().suffix(JourneyPlan.most - 1)
        returns = Array(saved) + earlier.compactMap(available) + options.journeys
        return !retry
    }
}
