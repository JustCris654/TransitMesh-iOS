import Foundation

/// What the backend knows now of the rides of a journey. For `Journey.updated(with:)`.
public struct JourneyNews: Hashable, Codable, Sendable {
    package enum Answer: Hashable, Codable, Sendable {
        case ride(RideNews)
        case unknown
        case unanswered
    }

    package var rides: [Ride.ID: Answer]
    public var askedAt: Date
    /// Whether other departures were asked for, and could be read: then a ride without any has none for two hours.
    package var hasAlternatives: Bool
    /// The ride the traveller was on board when the request was sent. The backend returns no alternative departures for it.
    package var rideUnderWay: Ride.ID?

    package init(rides: [Ride.ID: Answer], askedAt: Date, hasAlternatives: Bool, rideUnderWay: Ride.ID? = nil) {
        self.rides = rides
        self.askedAt = askedAt
        self.hasAlternatives = hasAlternatives
        self.rideUnderWay = rideUnderWay
    }
}

package struct RideNews: Hashable, Codable, Sendable {
    package struct Stop: Hashable, Codable, Sendable {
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

    package struct Change: Hashable, Codable, Sendable {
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
            guard let ride = legs[index].ride, let answer = news.rides[ride.id] else { continue }
            journey.legs[index].take(answer, at: now)
        }
        if news.hasAlternatives { journey.forgetAlternatives(missingIn: news) }
        // Who has left keeps the way to the first stop, and waits there for a late vehicle. A journey that starts at the stop
        // leaves with the vehicle.
        let start = hasLeft(at: now) ? departure.instant : now
        journey.fitWalks(leaving: hasLeft(at: now) && !startsAtStop ? start : max(start, journey.latestDeparture))
        for change in journey.changes {
            // Else it was said of other times: those of the timetable, when the last live ones are kept.
            guard var ride = journey.legs[change.ride].ride, case .ride(let update) = news.rides[ride.id],
                let said = update.change, abs(said.spare - change.spare) < 1
            else { continue }
            ride.isTightChange = said.isTight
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
        if rides.isEmpty { return }
        var time = start
        for index in legs.indices {
            guard legs[index].ride == nil else {
                time = legs[index].arrival.best.instant
                continue
            }
            let duration = legs[index].duration
            time = max(time, legs[index].notBefore ?? .distantPast)
            legs[index].departure.best.instant = time
            time += duration
            legs[index].arrival.best.instant = time
            if case .shared = legs[index].kind { continue }
            if index > 0, legs[index - 1].ride != nil { legs[index].from = legs[index - 1].to }
            if index + 1 < legs.count, legs[index + 1].ride != nil { legs[index].to = legs[index + 1].from }
        }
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
        // The backend itself keeps a live run for ten minutes after its feed has lost it. Then it has the timetable, which knows
        // nothing of a delay: the last live times are better, also for who looks again only later. A cancellation or an added
        // run it has until the feed takes it back. That counts after two minutes, because a server that starts again has none of
        // them for a moment, and not once the run should have left: then the feed has only dropped it.
        let isAhead = now < (departure.scheduled ?? departure.best).instant
        let isTakenBack = isAhead && isOld
        let keepsNews = ride.wasLive || (ride.state == .canceled && !isTakenBack)
        if case .ride(let news) = answer {
            ride.alerts = news.alerts
            // A feed can drop it for a while: its age tells for how long it counts.
            ride.vehicle = news.vehicle ?? ride.vehicle
            // Without any see `forgetAlternatives`.
            if !news.alternatives.isEmpty { ride.alternatives = news.alternatives }
        }
        switch answer {
        case .ride(let news) where !(news.isTimetable && keepsNews):
            take(news, for: &ride, at: now)
        case .unknown where isTakenBack: ride.state = .unknown
        default: if isOld { ride.loseSight() }
        }
        // Of a vehicle that is at the stop the backend tells the moment of its last position, and that is half a minute old: it
        // can still stand there.
        ride.isGone = departure.best.instant + 30 <= now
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
    /// vehicle can be there: the times count as they come. But when it has never had one, the answer has the timetable for that
    /// stop, although the run is live. While that is ahead it is the best time: the vehicle has not been there. Afterwards
    /// nobody knows when it was.
    private mutating func take(_ news: RideNews, for ride: inout Ride, at now: Date) {
        guard let first = news.stops.first, let last = news.stops.last else { return }
        func update(_ time: inout ServiceTime, _ knownAt: inout Date, to new: ServiceTime, of stop: RideNews.Stop) {
            time = new
            knownAt = news.state == .live && stop.state == .timetable && new.instant <= now ? .distantPast : now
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
