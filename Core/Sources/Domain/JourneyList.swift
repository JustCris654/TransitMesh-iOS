import Foundation

extension JourneyPlan {
    public enum Side: Hashable, Sendable { case earlier, later }

    /// Earlier departures first, for a search by arrival too, so that "earlier" goes above and "later" below. By
    /// departure and not by arrival, because it is what a traveller has to catch, and what a timetable is sorted by.
    static func timetableOrder(_ first: Journey, _ second: Journey) -> Bool {
        func order(_ journey: Journey) -> (ServiceTime, ServiceTime, Int) {
            (journey.departure, journey.legs[journey.legs.count - 1].arrival.best, journey.rides.count)
        }
        return order(first) < order(second)
    }

    /// The question whose answer continues this list on one side, for `adding(_:)`. `nil` when the list is empty.
    public func request(for side: Side, of request: JourneyRequest) -> JourneyRequest? {
        // A walk or a shared vehicle leaves at any time: it says nothing about where the list ends.
        let timed = journeys.filter { !$0.rides.isEmpty }
        let ends = timed.isEmpty ? journeys : timed
        var next = request
        switch side {
        case .earlier:
            guard let first = ends.compactMap(\.legs.last?.arrival.best.instant).min() else { return nil }
            next.time = .arrival(first - 1)
        case .later:
            guard let last = ends.map(\.departure.instant).max() else { return nil }
            next.time = .departure(last + 1)
        }
        return next
    }

    /// The list with the journeys of `more` that it does not have yet. As many as before: there are no others on that side.
    public func adding(_ more: JourneyPlan) -> JourneyPlan {
        var known = Set(journeys.map(\.id))
        return JourneyPlan(
            journeys: journeys + more.journeys.filter { known.insert($0.id).inserted },
            silentFeeds: silentFeeds + more.silentFeeds.filter { !silentFeeds.contains($0) },
            expiredFeeds: expiredFeeds + more.expiredFeeds.filter { !expiredFeeds.contains($0) },
            receivedAt: min(receivedAt, more.receivedAt))
    }
}
