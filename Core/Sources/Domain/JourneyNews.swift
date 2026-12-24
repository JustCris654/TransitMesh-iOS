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
        /// When the vehicle was last seen on its way here, a moment ago. `nil`: it is not known, or may have been here.
        package var comingAt: Date?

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
    /// that can be hours old, and the traveller still on board. For the backend too a run is at most six hours late.
    package func ridesLeft(at now: Date) -> [Int] {
        rides.filter { legs[$0].ride?.isOver == false && now < legs[$0].arrival.best.instant + 6 * 3600 }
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
            if let said = update.change, abs(said.spare - change.spare) < 1 { ride.isTightChange = said.isTight }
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
    /// Nobody can take the ride.
    fileprivate var isRefusal: Bool {
        state == .canceled || stops.first?.state == .canceled || stops.last?.state == .canceled
    }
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
        // A feed drops a run for a minute or two, mostly when it leaves, and for good when it ends. Its last times count
        // for that long, and always once it had to leave: the timetable does not know when a late or an early one arrives.
        let isOld = now > ride.knownAt + RunState.liveLimit
        let hadToLeave = min(departure.best, departure.scheduled ?? departure.best).instant <= now
        let keepsTimes = hadToLeave || (ride.wasLive && !isOld)
        // A run that is canceled after the traveller has got off did take place.
        let tookPlace = ride.isGone && departure.best.instant <= ride.knownAt && arrival.best.instant <= now
        var isComing = (toStart: false, toEnd: false)
        if case .ride(let news) = answer {
            isComing = (toStart: news.stops.first?.comingAt != nil, toEnd: news.stops.last?.comingAt != nil)
            ride.alerts = news.alerts
            // The backend looks two hours ahead: the plan can know a later one.
            if !news.alternatives.isEmpty { ride.alternatives = news.alternatives }
        }
        switch answer {
        case .ride(let news)
        where news.isRefusal ? !tookPlace : (news.state != .timetable || !ride.wasLive || !keepsTimes):
            take(news, for: &ride, at: now)
        case .unknown where !keepsTimes: ride.state = .unknown
        default: if isOld { ride.loseSight() }
        }
        ride.isGone = departure.best.instant <= now && !isComing.toStart
        if arrival.best.instant > now || isComing.toEnd || ride.refusal != nil {
            (ride.endedAt, ride.isOver) = (nil, false)
        } else if answer != .unanswered {
            let end = ride.endedAt ?? now
            (ride.endedAt, ride.isOver) = (end, now >= end + RunState.liveLimit)
        }
        kind = .ride(ride)
    }

    private mutating func take(_ news: RideNews, for ride: inout Ride, at now: Date) {
        guard let first = news.stops.first, let last = news.stops.last else { return }
        let (wasLive, askedAt) = (ride.wasLive, ride.knownAt)
        /// `confirmedAt` is when an answer last predicted `best`, or had the stop still to come.
        func update(_ best: inout ServiceTime, _ confirmedAt: inout Date, to time: ServiceTime, of stop: RideNews.Stop) {
            // The timetable, which counted until now, says nothing of when a run that is live has passed a stop.
            if !wasLive { (best, confirmedAt) = (time, .distantPast) }
            let hadPassed = best.instant <= confirmedAt
            let isPredicted = stop.state.isLive || news.state != .live
            if time.instant > now {
                (best, confirmedAt) = (time, now)
            } else if let comingAt = stop.comingAt {
                // While a vehicle waits on its way to a stop, sources predict it for a moment ago, or not any more.
                best.instant = max(time.instant, comingAt)
                confirmedAt = now
            } else if isPredicted, !hadPassed || (best < time && askedAt < best.instant + RunState.liveLimit) {
                // A later time than the known one is better only at first: a run that was dropped can come back with later
                // times for all its stops.
                (best, confirmedAt) = (time, now)
            } else {
                // The answer has lost the last prediction, and gives the timetable or an earlier time.
                best.instant = min(best.instant, now)
            }
        }
        update(&departure.best, &ride.departureKnownAt, to: first.departure, of: first)
        update(&arrival.best, &ride.arrivalKnownAt, to: last.arrival, of: last)
        (departure.scheduled, arrival.scheduled) = (news.scheduledDeparture, news.scheduledArrival)
        for (index, stop) in zip(ride.passes.indices, news.stops.dropFirst()) {
            for (time, new) in [(\Ride.Pass.arrival, stop.arrival), (\.departure, stop.departure)] {
                var confirmedAt = askedAt
                update(&ride.passes[index][keyPath: time], &confirmedAt, to: new, of: stop)
            }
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
