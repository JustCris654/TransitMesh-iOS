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
    package var vehicle: Vehicle?
    package var alerts: [Alert]
    package var change: Change?
    package var alternatives: [Ride.Alternative]

    package init(
        state: Ride.State, scheduledDeparture: ServiceTime?, scheduledArrival: ServiceTime?, stops: [Stop], vehicle: Vehicle?,
        alerts: [Alert], change: Change?, alternatives: [Ride.Alternative]
    ) {
        self.state = state
        self.scheduledDeparture = scheduledDeparture
        self.scheduledArrival = scheduledArrival
        self.stops = stops
        self.vehicle = vehicle
        self.alerts = alerts
        self.change = change
        self.alternatives = alternatives
    }
}

extension Journey {
    /// The positions in `legs` of the rides to ask news of. A ride is not over because its last known arrival has passed:
    /// that can be hours old, and the traveller still on board. For the backend too a run is at most six hours late.
    package func ridesLeft(at now: Date) -> [Int] {
        rides.filter { legs[$0].ride?.isOver == false && now < legs[$0].arrival.best.instant + 6 * 3600 }
    }

    /// Its last known arrival was two minutes ago. It can still be late: it is asked for until it `isOver`. One that nobody can
    /// take has no end: it is asked for with the ride before, to know what else leaves.
    package func shouldHaveEnded(_ ride: Int, at now: Date) -> Bool {
        legs[ride].ride?.refusal == nil && legs[ride].arrival.best.instant + RunState.liveLimit <= now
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
        // Who has left keeps the way to the first stop, and waits there for a late vehicle. A journey that starts at the stop
        // leaves with the vehicle.
        let start = hasLeft(at: now) ? departure.instant : now
        journey.fitWalks(leaving: hasLeft(at: now) && !startsAtStop ? start : max(start, journey.latestDeparture))
        for (before, change) in zip(rides, journey.changes) {
            guard var ride = journey.legs[change.ride].ride, case .ride(let update) = news.rides[ride.run] else { continue }
            // Then the ride before can have been a question of its own: this one knew only when that should have arrived.
            let isAlone = shouldHaveEnded(before, at: now)
            // Else it was said of other times: those of the timetable, when the last live ones are kept.
            if !isAlone, let said = update.change, abs(said.spare - change.spare) < 1 { ride.isTightChange = said.isTight }
            if !update.alternatives.isEmpty {
                let arrival = isAlone ? nil : legs[before].ride.flatMap { news.arrival(of: $0.run) }
                ride.alternativesAfter = arrival ?? legs[before].arrival.best.instant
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
            time.instant = max(time.instant, legs[index].notBefore ?? .distantPast)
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
    /// The feed does not have the run now, or never had it.
    fileprivate var isTimetable: Bool { state == .timetable && stops.allSatisfy { $0.state == .timetable } }
}

extension Ride {
    fileprivate var wasLive: Bool { state == .live || state == .unanswered(wasLive: true) }

    /// A canceled ride stays canceled until its feed says something else.
    fileprivate mutating func loseSight() {
        if state == .live || state == .timetable { state = .unanswered(wasLive: state == .live) }
    }
}

extension Leg {
    fileprivate mutating func take(_ answer: JourneyNews.Answer, at now: Date) {
        guard var ride else { return }
        let isOld = now > ride.knownAt + RunState.liveLimit
        // Feeds lose a run for some minutes, and for good when it ends. What they said last is then better than the timetable,
        // which knows nothing of a delay. Before the run has to leave only for ten minutes: a first prediction can be wrong by
        // more than an hour. For who looks again only after that an older one counts, unless the vehicle would have left more
        // than two minutes early: none of 68 did.
        let planned = (departure.scheduled ?? departure.best).instant
        let isRecent = min(now, planned) <= ride.knownAt + 600
        let counts = isRecent || (planned <= now && planned - 120 <= departure.best.instant)
        let keepsNews = counts && (ride.wasLive || ride.state == .canceled)
        if case .ride(let news) = answer {
            ride.alerts = news.alerts
            // A feed can drop it for a while: its age tells for how long it counts.
            ride.vehicle = news.vehicle ?? ride.vehicle
            // The backend looks two hours ahead: the plan can know a later one.
            if !news.alternatives.isEmpty { ride.alternatives = news.alternatives }
        }
        switch answer {
        case .ride(let news) where !(news.isTimetable && keepsNews):
            take(news, for: &ride, keepsTimes: counts && ride.wasLive, at: now)
        case .unknown where isOld && !keepsNews && departure.best.instant > now: ride.state = .unknown
        default: if isOld { ride.loseSight() }
        }
        ride.isGone = departure.best.instant <= now
        if answer != .unanswered {
            // The arrival can still move by about as much as its last prediction looked ahead. Without one nobody knows whether
            // the run is late, or its feed has just lost it.
            let foresight = ride.wasLive ? max(0, arrival.best.instant.timeIntervalSince(ride.arrivalKnownAt)) : .infinity
            let end = max(arrival.best, arrival.scheduled ?? arrival.best).instant + min(foresight + RunState.liveLimit, 3600)
            // Who still waits for a ride that does not take place needs its other departures.
            ride.isOver = ride.refusal == nil && end <= now
        }
        kind = .ride(ride)
    }

    /// For a stop that the vehicle has passed the backend keeps the last prediction, and it does not tell a time before the
    /// vehicle can be there: the times count as they come. But when it has never had one, or has forgotten it, the answer has
    /// the timetable for that stop, although the run is live. While that is ahead it is the best time: the vehicle has not been
    /// there. Afterwards nobody knows when it was, and the last known time counts more, if there is one (`keepsTimes`).
    private mutating func take(_ news: RideNews, for ride: inout Ride, keepsTimes: Bool, at now: Date) {
        guard let first = news.stops.first, let last = news.stops.last else { return }
        func update(_ time: inout ServiceTime, _ knownAt: inout Date, to new: ServiceTime, of stop: RideNews.Stop) {
            if news.state != .live || stop.state != .timetable || new.instant > now {
                (time, knownAt) = (new, now)
            } else if !keepsTimes {
                (time, knownAt) = (new, .distantPast)
            }
        }
        update(&departure.best, &ride.departureKnownAt, to: first.departure, of: first)
        update(&arrival.best, &ride.arrivalKnownAt, to: last.arrival, of: last)
        (departure.scheduled, arrival.scheduled) = (news.scheduledDeparture, news.scheduledArrival)
        for (index, stop) in zip(ride.passes.indices, news.stops.dropFirst()) {
            (ride.passes[index].arrival, ride.passes[index].departure) = (stop.arrival, stop.departure)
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
