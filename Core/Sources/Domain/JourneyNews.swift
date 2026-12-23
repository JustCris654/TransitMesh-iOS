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
    /// The positions in `legs` of the rides to ask news of. A ride ends two minutes after its arrival: until then the
    /// prediction can still move, and after that nothing takes it back.
    package func ridesLeft(at now: Date) -> [Int] {
        rides.filter { legs[$0].arrival.best.instant + RunState.liveLimit > now }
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

extension Leg {
    fileprivate mutating func take(_ answer: JourneyNews.Answer, at now: Date) {
        guard var ride else { return }
        switch answer {
        case .ride(let news):
            take(news, at: now)
            return
        case .unknown: ride.state = .unknown
        // A canceled ride stays canceled until its feed says something else.
        case .unanswered where ride.state == .live || ride.state == .timetable:
            ride.state = .unanswered(wasLive: ride.state == .live)
        case .unanswered: break
        }
        kind = .ride(ride)
    }

    /// A time that is not live any more is kept when it was, for as long as it is worth more than the timetable.
    private mutating func take(_ news: RideNews, at now: Date) {
        guard var ride, let first = news.stops.first, let last = news.stops.last else { return }
        defer { kind = .ride(ride) }
        ride.alerts = news.alerts
        // The backend looks two hours ahead: the plan can know a later one.
        if !news.alternatives.isEmpty { ride.alternatives = news.alternatives }
        let wasLive = ride.state == .live || ride.state == .unanswered(wasLive: true)
        if news.state == .timetable, wasLive {
            if now.timeIntervalSince(ride.knownAt) <= RunState.liveLimit {
                ride.state = .live
                return
            }
            // The timetable cannot be right about what it has before the last live answer, and what was still to come then:
            // a bus an hour late has not left an hour ago.
            func isRefuted(_ time: ServiceTime, last: ServiceTime) -> Bool {
                time.instant <= ride.knownAt && ride.knownAt < last.instant
            }
            if isRefuted(first.departure, last: departure.best) || isRefuted(last.arrival, last: arrival.best) {
                ride.state = .unanswered(wasLive: true)
                return
            }
        }
        /// In a live ride the stops behind the vehicle go back to the timetable.
        func best(_ time: ServiceTime, _ state: RunState, last: ServiceTime) -> ServiceTime {
            let isBehind = news.state == .live && wasLive && !state.isLive && last.instant <= now + RunState.liveLimit
            return isBehind ? last : time
        }
        departure = RunTime(
            best: best(first.departure, first.state, last: departure.best), scheduled: news.scheduledDeparture)
        arrival = RunTime(best: best(last.arrival, last.state, last: arrival.best), scheduled: news.scheduledArrival)
        for (index, stop) in zip(ride.passes.indices, news.stops.dropFirst()) {
            ride.passes[index].arrival = best(stop.arrival, stop.state, last: ride.passes[index].arrival)
            ride.passes[index].departure = best(stop.departure, stop.state, last: ride.passes[index].departure)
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
