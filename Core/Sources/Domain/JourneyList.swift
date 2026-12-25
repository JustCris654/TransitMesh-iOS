import Foundation

extension Journey {
    /// Why to choose a journey among those of a list.
    public enum Label: Hashable, Sendable {
        /// The shortest from door to door, not the first to arrive.
        case fastest
        case fewestChanges, leastWalking
    }
}

extension JourneyPlan {
    /// The journeys that stand out: better than most of the others by what a traveller notices. Often there is none.
    ///
    /// One label for a journey, the first of the three that fits, and one journey for a label. When the journey that is
    /// best in something has a label already, no other one gets that label: it would seem better than it is.
    public func labels(for request: JourneyRequest) -> [Journey.ID: Journey.Label] {
        var labels: [Journey.ID: Journey.Label] = [:]
        func give(_ label: Journey.Label, among journeys: [Journey], by value: (Journey) -> Int, noticed: (Int) -> Int) {
            guard let least = journeys.map(value).min() else { return }
            let best = journeys.filter { value($0) == least }
            let worse = journeys.filter { value($0) >= least + noticed(least) }
            guard worse.count * 2 > journeys.count - 1, best.allSatisfy({ labels[$0.id] == nil }),
                let first = best.min(by: { cost($0, for: request) < cost($1, for: request) })
            else { return }
            labels[first.id] = label
        }
        // As they are written: what looks the same is the same.
        let possible = journeys.filter { $0.obstacle == nil && !request.time.isMissed(by: $0) }
        // Less than five minutes are not worth a choice, nor five in a journey of hours.
        give(.fastest, among: possible, by: { $0.minutes ?? 0 }, noticed: { max(5, $0 / 20) })
        // That a journey on foot has no changes and most walking is no news, nor that one by bicycle has no walking.
        give(.fewestChanges, among: possible.filter { !$0.rides.isEmpty }, by: { $0.rides.count }, noticed: { _ in 1 })
        give(
            .leastWalking, among: possible.filter { !$0.id.vehicles.isEmpty && $0.use != .wholeWay },
            by: { Int(($0.walking / 60).rounded()) },
            noticed: { _ in 5 })
        return labels
    }

    /// The journey to show on the map before the traveller chooses: the one that feels shortest, counted from the time
    /// of the search, because a journey in three hours is not better for being a minute shorter. `nil` when none can
    /// be made at that time.
    public func shownFirst(for request: JourneyRequest) -> Journey? {
        // The clocks of phone and server are not the same.
        journeys.filter { $0.obstacle == nil && !request.time.isMissed(by: $0) && distance($0, from: request) > -120 }
            .min { cost($0, for: request) < cost($1, for: request) }
    }

    private func cost(_ journey: Journey, for request: JourneyRequest) -> TimeInterval {
        abs(distance(journey, from: request)) + journey.feltDuration
    }

    /// Seconds between the time of the search and the journey. Negative when it leaves too early, or arrives too late.
    private func distance(_ journey: Journey, from request: JourneyRequest) -> TimeInterval {
        switch request.time {
        case .now: journey.departure.instant.timeIntervalSince(receivedAt)
        case .departure(let earliest): journey.departure.instant.timeIntervalSince(earliest)
        case .arrival(let latest): latest.timeIntervalSince(journey.lastArrival)
        }
    }

    public enum Side: Hashable, Sendable { case earlier, later }

    /// Earlier departures first, for a search by arrival too, so that "earlier" goes above and "later" below. By
    /// departure and not by arrival, because it is what a traveller has to catch, and what a timetable is sorted by.
    static func timetableOrder(_ first: Journey, _ second: Journey) -> Bool {
        func order(_ journey: Journey) -> (ServiceTime, ServiceTime, Int) {
            (journey.departure, journey.legs[journey.legs.count - 1].arrival.best, journey.rides.count)
        }
        return order(first) < order(second)
    }

    /// The most journeys of one kind in an answer: those without the own vehicle, and those of each of its uses.
    package static let most = 5

    /// Where a list ends on a side. The backend fills each kind by itself, so the metros of the next half hour come with
    /// trains for the bicycle that leave hours later: it ends with the kind that ends first.
    struct End: Hashable, Codable {
        /// Where the next question goes on: from the last departure, or on the earlier side from the first arrival. `nil`: no
        /// timetable says where the list ends.
        var next: Date?
        /// The last departure, or the first one, of what the list shows.
        var shown: Date?

        init(of journeys: [Journey], on side: Side, hasLooked: Bool) {
            // A walk, a shared or an own vehicle leaves at any time: it says nothing about where the list ends.
            let kinds = Dictionary(grouping: journeys, by: \.use).values
                .map { (isFull: $0.count >= most, timed: $0.filter { !$0.rides.isEmpty }) }
                .filter { !$0.timed.isEmpty }
            // One that has room for more has no others, as far as the search has looked.
            let full = hasLooked ? kinds.filter(\.isFull) : []
            let ending = (full.isEmpty ? kinds : full).map(\.timed)
            if side == .earlier {
                next = ending.compactMap { $0.map(\.lastArrival).min() }.max()
                let starts = ending.compactMap { $0.map(\.departure.instant).min() }
                shown = full.isEmpty ? starts.min() : starts.max()
            } else {
                let ends = ending.compactMap { $0.map(\.departure.instant).max() }
                next = ends.min()
                shown = full.isEmpty ? ends.max() : next
            }
        }
    }

    /// Puts into the list what is between its ends, and keeps the rest for when it gets there. Nothing leaves the list.
    mutating func take(_ others: [Journey]) {
        var known = Set((journeys + beyond).map(\.id))
        beyond += others.filter { known.insert($0.id).inserted }
        let isShown = { [start, end] (journey: Journey) in
            let departure = journey.departure.instant
            return journey.rides.isEmpty
                || (start.shown ?? .distantPast) <= departure && departure <= (end.shown ?? .distantFuture)
        }
        journeys = (journeys + beyond.filter(isShown)).sorted(by: Self.timetableOrder)
        beyond.removeAll(where: isShown)
    }

    /// The question whose answer continues this list on one side, for `adding(_:)`. `nil` when there is nothing to
    /// continue: an empty list has only the side where its search looked.
    ///
    /// It looks over twelve hours, the most that the backend allows, so that after the last bus of the evening come those
    /// of the morning. Where many leave it costs no more: the answer is full with the next ones.
    public func request(for side: Side, of request: JourneyRequest) -> JourneyRequest? {
        var next = request
        next.window = 43200
        switch side {
        case .earlier:
            if let first = start.next ?? journeys.map(\.lastArrival).min() {
                next.time = .arrival(first - 1)
            } else if case .arrival = request.time {
                next.time = .arrival(horizon(of: request))
            } else {
                return nil
            }
        case .later:
            if let last = end.next ?? journeys.map(\.departure.instant).max() {
                next.time = .departure(last + 1)
            } else if case .arrival = request.time {
                return nil
            } else {
                next.time = .departure(horizon(of: request))
            }
        }
        return next
    }

    /// How far the search has looked: the last departure, or for an arrival the earliest one. What comes after it, or
    /// before, is not known.
    public func horizon(of request: JourneyRequest) -> Date {
        // Three hours are those of the contract, for who does not say.
        let window = TimeInterval(request.window ?? 10800)
        return switch request.time {
        case .now: receivedAt + window
        case .departure(let earliest): earliest + window
        case .arrival(let latest): latest - window
        }
    }

    /// The list with the journeys of `more`, the answer to `request(for:of:)`, that it does not have yet, as far as it is
    /// complete now. When there are none it can still have moved on. When the next question is the same as before, there are
    /// no others within twelve hours.
    public func adding(_ more: JourneyPlan, on side: Side) -> JourneyPlan {
        var longer = self
        longer.silentFeeds += more.silentFeeds.filter { !silentFeeds.contains($0) }
        longer.expiredFeeds += more.expiredFeeds.filter { !expiredFeeds.contains($0) }
        longer.receivedAt = min(receivedAt, more.receivedAt)
        switch side {
        case .earlier:
            longer.start.next = [start.next, more.start.next].compactMap(\.self).min()
            // Where nobody leaves any more, there is nothing to wait for.
            longer.start.shown = more.start.shown.map { min($0, start.shown ?? $0) } ?? .distantPast
        case .later:
            longer.end.next = [end.next, more.end.next].compactMap(\.self).max()
            longer.end.shown = more.end.shown.map { max($0, end.shown ?? $0) } ?? .distantFuture
        }
        longer.take(more.journeys + more.beyond)
        return longer
    }

    /// Puts `journey` in the place of the one with `id`.
    public mutating func replace(_ id: Journey.ID, with journey: Journey) {
        journeys.removeAll { $0.id == id || $0.id == journey.id }
        beyond.removeAll { $0.id == journey.id }
        journeys.append(journey)
        journeys.sort(by: Self.timetableOrder)
    }
}

extension JourneyRequest.Time {
    /// Whether a journey gets there after the latest arrival, by its clock. No search finds one, but the list can go on after
    /// it, and a delay can come.
    public func isMissed(by journey: Journey) -> Bool {
        guard case .arrival(let latest) = self, let arrival = journey.arrival else { return false }
        return arrival.instant >= latest + 60
    }
}

extension Journey {
    /// Also of one that cannot be made any more.
    fileprivate var lastArrival: Date { legs[legs.count - 1].arrival.best.instant }

    /// The duration in seconds on board, with the weights of docs/research/similar-apps-and-ux.md, section 3.3.
    ///
    /// They are averages, those of a change British and from before 1995, and people differ much. Good enough to pick
    /// one journey to show, not to hide the others or to change their order.
    fileprivate var feltDuration: TimeInterval {
        var felt: TimeInterval = 0
        var last: Leg?
        for (index, leg) in legs.enumerated() {
            let waiting = index == 0 ? 0 : leg.departure.best.instant.timeIntervalSince(legs[index - 1].arrival.best.instant)
            felt += waiting * 1.8 + leg.duration * (leg.mode == .walk ? 1.7 : 1)
            guard leg.mode != .walk else { continue }
            // To take or leave a shared or an own vehicle is a bother too.
            if let last { felt += (last.isTrain && leg.isTrain ? 13 : 5) * 60 }
            last = leg
        }
        // Between trains 13 minutes with a safe connection, and 39 with the risk to lose half an hour.
        return felt + Double(changes.filter { $0.verdict == .tight }.count) * 26 * 60
    }
}

extension Leg {
    /// Not a metro or a monorail, which are changes in town.
    fileprivate var isTrain: Bool { ride.map { $0.line.mode == .rail && ![1, 12].contains($0.line.routeType) } ?? false }
}
