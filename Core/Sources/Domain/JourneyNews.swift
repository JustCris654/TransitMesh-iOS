import Foundation

/// What the backend knows now of the rides of a journey. For `Journey.updated(with:)`.
public struct JourneyNews: Hashable, Sendable {
    package enum Answer: Hashable, Sendable {
        case ride(RideNews)
        case unknown
        case unanswered
    }

    package var rides: [RunID: Answer]
    public var askedAt: Date

    package init(rides: [RunID: Answer], askedAt: Date) {
        self.rides = rides
        self.askedAt = askedAt
    }
}

package struct RideNews: Hashable, Sendable {
    package struct Stop: Hashable, Sendable {
        package var arrival: ServiceTime
        package var departure: ServiceTime
        package var state: RunState
        package var newPlatform: LegEnd.Platform?

        package init(arrival: ServiceTime, departure: ServiceTime, state: RunState, newPlatform: LegEnd.Platform?) {
            self.arrival = arrival
            self.departure = departure
            self.state = state
            self.newPlatform = newPlatform
        }
    }

    package struct Change: Hashable, Sendable {
        package var spare: TimeInterval
        package var isTight: Bool

        package init(spare: TimeInterval, isTight: Bool) {
            self.spare = spare
            self.isTight = isTight
        }
    }

    package var state: Ride.State
    package var scheduledDeparture: ServiceTime?
    package var scheduledArrival: ServiceTime?
    /// Every stop from the first to the last of the ride, both included.
    package var stops: [Stop]
    package var alerts: [Alert]
    package var change: Change?
    package var alternatives: [Ride.Alternative]

    package init(
        state: Ride.State, scheduledDeparture: ServiceTime?, scheduledArrival: ServiceTime?, stops: [Stop], alerts: [Alert],
        change: Change?, alternatives: [Ride.Alternative]
    ) {
        self.state = state
        self.scheduledDeparture = scheduledDeparture
        self.scheduledArrival = scheduledArrival
        self.stops = stops
        self.alerts = alerts
        self.change = change
        self.alternatives = alternatives
    }
}

extension Journey {
    /// The positions in `legs` of the rides to ask news of. A ride is not over because its last known arrival has passed:
    /// that can be hours old, and the traveller still on board. It is two minutes after the first answer that follows,
    /// because a feed can drop a late run for that long. For the backend too a run is at most six hours late.
    package func ridesLeft(at now: Date) -> [Int] {
        rides.filter { index in
            let end = legs[index].ride?.endedAt.map { $0 + RunState.liveLimit }
            return now < end ?? legs[index].arrival.best.instant + 6 * 3600
        }
    }

    /// When the traveller can be at the stop where a ride starts: for the first one, by leaving at `earliest`.
    package func canBeAtStop(of index: Int, leaving earliest: Date) -> Date {
        let way = readyAt(index).instant
        return index == rides.first ? min(way, way + earliest.timeIntervalSince(departure.instant)) : way
    }

    /// The journey as it stands after `news`: rides that the news do not name stay as they are, so an answer that comes
    /// after the traveller has chosen another departure does no harm.
    public func updated(with news: JourneyNews) -> Journey {
        let now = news.askedAt
        var journey = self
        for index in rides {
            guard let run = legs[index].ride?.run, let answer = news.rides[run] else { continue }
            journey.legs[index].take(answer, at: now)
            journey.fitWalks(leaving: departure.instant)
        }
        // Who has left keeps the way to the first stop, and waits there for a late vehicle.
        journey.fitWalks(leaving: hasLeft(at: now) ? departure.instant : max(now, journey.latestDeparture))
        for (before, change) in zip(rides, journey.changes) {
            guard var ride = journey.legs[change.ride].ride, case .ride(let update) = news.rides[ride.run] else { continue }
            // Else it was said of other times: those of the timetable, when the last live ones are kept.
            if let said = update.change, said.spare == change.spare { ride.isTightChange = said.isTight }
            if !update.alternatives.isEmpty {
                ride.alternativesAfter =
                    legs[before].ride.flatMap { news.arrival(of: $0.run) } ?? legs[before].arrival.best.instant
            }
            journey.legs[change.ride].kind = .ride(ride)
        }
        return journey
    }

    /// As far as is known: who has a journey open follows it.
    func hasLeft(at now: Date) -> Bool { departure.instant <= now }

    /// When to leave so as to be at the first stop just in time.
    var latestDeparture: Date {
        guard let first = rides.first else { return departure.instant }
        return legs[first].departure.best.instant - legs[..<first].map(\.duration).reduce(0, +)
    }

    /// Moves what is between the rides to their times, and to their platforms.
    mutating func fitWalks(leaving start: Date) {
        guard let first = rides.first else { return }
        var time = ServiceTime(instant: start, offset: legs[first].departure.best.offset)
        for index in legs.indices {
            guard legs[index].ride == nil else {
                time = legs[index].arrival.best
                continue
            }
            let duration = legs[index].duration
            legs[index].departure.best = time
            time.instant += duration
            legs[index].arrival.best = time
            guard legs[index].mode == .walk else { continue }
            if index > 0, legs[index - 1].ride != nil { legs[index].from = legs[index - 1].to }
            if index + 1 < legs.count, legs[index + 1].ride != nil { legs[index].to = legs[index + 1].from }
        }
    }
}

extension JourneyNews {
    fileprivate func arrival(of run: RunID) -> Date? {
        if case .ride(let news) = rides[run] { news.stops.last?.arrival.instant } else { nil }
    }
}

extension RideNews {
    /// Nobody can take the ride.
    fileprivate var isRefusal: Bool {
        state == .canceled || stops.first?.state == .canceled || stops.last?.state == .canceled
    }
}

extension Ride {
    /// How long before a vehicle leaves a prediction is still worth more than a guess afterwards.
    fileprivate static let foresight: TimeInterval = 900

    fileprivate var wasLive: Bool { state == .live || state == .unanswered(wasLive: true) }

    /// Whether the last live times are still worth more than the timetable.
    fileprivate func wasLiveLately(at now: Date) -> Bool { wasLive && now <= knownAt + RunState.liveLimit }

    /// A canceled ride stays canceled until its feed says something else.
    fileprivate mutating func loseSight() {
        if state == .live || state == .timetable { state = .unanswered(wasLive: state == .live) }
    }
}

extension Leg {
    fileprivate mutating func take(_ answer: JourneyNews.Answer, at now: Date) {
        guard var ride else { return }
        // A feed drops a run for a minute or two, mostly when it leaves, and for good when it ends. Its last times count
        // for that long, and always once it had to leave: a bus an hour late has not left an hour ago, and who is on
        // board of a run that is not in the data any more still arrives.
        let hadToLeave = min(departure.best, departure.scheduled ?? departure.best).instant <= now
        let keepsTimes = hadToLeave || ride.wasLiveLately(at: now)
        // And a cancellation after the arrival does not undo a ride that was under way.
        let tookPlace = departure.best.instant <= ride.knownAt && arrival.best.instant <= now
        if case .ride(let news) = answer {
            ride.alerts = news.alerts
            // The backend looks two hours ahead: the plan can know a later one.
            if !news.alternatives.isEmpty { ride.alternatives = news.alternatives }
        }
        switch answer {
        case .unanswered:
            ride.loseSight()
        case .unknown where !keepsTimes:
            ride.state = .unknown
        case .ride(let news)
        where news.isRefusal ? !tookPlace : (news.state != .timetable || !ride.wasLive || !keepsTimes):
            take(news, for: &ride, at: now)
        case .ride, .unknown:
            if ride.wasLiveLately(at: now) { ride.state = .live } else { ride.loseSight() }
        }
        if arrival.best.instant > now || ride.refusal != nil {
            ride.endedAt = nil
        } else if answer != .unanswered {
            ride.endedAt = ride.endedAt ?? now
        }
        kind = .ride(ride)
    }

    private mutating func take(_ news: RideNews, for ride: inout Ride, at now: Date) {
        guard let first = news.stops.first, let last = news.stops.last else { return }
        // In a live ride the stops behind the vehicle have no prediction any more. They go back to the timetable, which
        // does not know when it was there.
        let ahead = news.state == .live ? news.stops.firstIndex { $0.state.isLive } ?? news.stops.count : 0
        let delay = news.scheduledArrival.map { last.arrival.instant.timeIntervalSince($0.instant) } ?? 0

        // When the vehicle is early the backend gives them the time of its next stop instead, a later one in every answer,
        // up to the timetable. In Rome half of the stops behind a bus moved by more than a minute, some by seven.
        let (planned, known) = (first.departure.instant, departure.best.instant)
        let drifts =
            first.state.isLive && known <= now + 60 && first.departure == news.stops.dropFirst().first?.arrival
            && first.departure < news.scheduledDeparture ?? first.departure
        let hasLeft = ahead > 0 && min(known, planned) <= now
        departure = RunTime(best: first.departure, scheduled: news.scheduledDeparture)
        if let seenAt = ride.departureSeenAt, drifts || (hasLeft && known <= seenAt + Ride.foresight) {
            // It left when it was expected to, or some time before.
            departure.best.instant = min(known, now)
            if known > now { ride.leftBetween = min(seenAt, now)...known }
        } else if ahead > 0, planned <= now {
            // It was about as late as it is now at the end: on real runs up to four minutes more than that, and an early one
            // can have been early there too. Who comes only after now has lost it, unless it is still to come.
            let late = planned + max(0, delay)
            departure.best.instant = min(late, now)
            ride.leftBetween = planned + min(0, delay)...max(late, min(late + 300, now))
            ride.departureSeenAt = now
        } else {
            ride.leftBetween = nil
            ride.departureSeenAt = first.state.isLive ? now : nil
        }
        // What comes after the last stop is not in the answer: an early vehicle that should have arrived has.
        let hasArrived = ride.wasLive && last.state.isLive && arrival.best.instant <= now
        let isEarly = last.arrival < news.scheduledArrival ?? last.arrival
        arrival = RunTime(
            best: hasArrived && isEarly ? min(arrival.best, last.arrival) : last.arrival, scheduled: news.scheduledArrival)

        let recent = ride.wasLive ? ride.knownAt + Ride.foresight : .distantPast
        for (index, stop) in zip(ride.passes.indices, news.stops.dropFirst()) {
            func best(_ time: ServiceTime, known: ServiceTime) -> ServiceTime {
                guard index + 1 < ahead else { return time }
                let passed = known.instant <= recent ? known.instant : time.instant + max(0, delay)
                return ServiceTime(instant: min(passed, max(now, time.instant)), offset: time.offset)
            }
            ride.passes[index].arrival = best(stop.arrival, known: ride.passes[index].arrival)
            ride.passes[index].departure = best(stop.departure, known: ride.passes[index].departure)
            ride.passes[index].isSkipped = stop.state == .canceled
        }
        ride.skipsStart = first.state == .canceled
        ride.skipsEnd = last.state == .canceled
        from.newPlatform = first.newPlatform
        to.newPlatform = last.newPlatform
        ride.state = news.state
        ride.knownAt = now
    }
}
