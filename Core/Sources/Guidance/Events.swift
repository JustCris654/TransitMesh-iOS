import Domain
import Foundation

/// What changes the guidance.
public enum Event: Sendable {
    /// Nothing but the clock. Every second, because what lasts for some seconds counts, and what does not is forgotten.
    case tick
    case position(Position)
    /// How the rides stand: the answer for `Needs.rides`. `nil`: the backend did not answer.
    case news(JourneyNews?)
    /// The whole line of a ride, one of `Needs.lines`.
    case line(Trip)
    /// The answer to `Needs.search`, empty when there is no way. Not for a failure. One to an older search has no effect.
    case found([Journey], for: JourneyRequest)
    /// One of `Guide.proposals`, by its `id`.
    case choose(Journey)
    case tap(Tap)
    /// The answer to a `Question` that is not clear.
    case place(Placement)
}

public struct Position: Hashable, Codable, Sendable {
    public var coordinate: Coordinate
    /// Metres: the traveller is somewhere in this radius.
    public var accuracy: Double
    public var measuredAt: Date

    public init(coordinate: Coordinate, accuracy: Double, measuredAt: Date) {
        self.coordinate = coordinate
        self.accuracy = accuracy
        self.measuredAt = measuredAt
    }
}

/// A correction by the traveller, who is always right.
public enum Tap: String, Codable, Sendable {
    case boarded, gotOff, atStop
    /// Another way from here.
    case search
    /// The guess of a `Question` that is clear is right.
    case confirm
}

extension Guide {
    /// The next state, and the messages for the traveller.
    ///
    /// The events come in the order of their times. After 20 seconds without one the app did not run, and the guide looks
    /// for the traveller anew.
    public mutating func take(_ event: Event, at time: Date) -> [Message] {
        outbox = []
        moveClock(to: time)
        switch event {
        case .tick: renewSearch()
        case .position(let position): keep(position)
        case .news(let news): take(news)
        case .line(let trip): take(trip)
        case .found(let journeys, let request): take(journeys, for: request)
        case .choose(let journey): choose(journey)
        case .tap(let tap):
            correct(tap)
            // The traveller knows better than any position.
            guess = nil
        case .place(let placement):
            guard question?.options.contains(placement) == true else { break }
            settle(placement, waitingAt: placeNow)
            if placement.phase != .ride { startOnFoot() }
            guess = nil
        }
        if let guess, hasSignal {
            takeBack(guess)
            placingSince = now
        }
        if let placingSince { place(since: placingSince) }
        if let question, isAnswered(question) { self.question = nil }
        if placingSince == nil, phase != .done {
            dropGone()
            if !hasSignal { boardUnderground() }
            advance()
            offerAtStop()
            lookAhead()
            followArrivals()
        }
        renewAlert()
        defer { outbox = [] }
        return outbox
    }

    private mutating func moveClock(to time: Date) {
        let elapsed = time.timeIntervalSince(now)
        if elapsed < -Settings.clockSetBack { setClockBack(to: time) }
        now = max(now, time)
        // Also without any news.
        if let vehicle, seconds(since: vehicle.measuredAt) > Settings.maxVehicleAge { self.vehicle = nil }
        if let givenUp, seconds(since: givenUp.leg.departure.best.instant) > Settings.latest { self.givenUp = nil }
        // No position was measured in the meantime. Before anything else the traveller must be found, with the delay of
        // their vehicle from before: else who got off with the phone locked is put back on board.
        if elapsed >= Settings.pause, phase != .done {
            placingSince = now
            (trail, doubtful) = ([], [])
        }
    }

    /// The clock of the phone was set back. Nothing can have happened later than now: else no position, no question and no
    /// search counts until the clock is where it was.
    private mutating func setClockBack(to time: Date) {
        // Without a signal the vehicle goes on from where it is.
        if isAboard { progress.lag += time.timeIntervalSince(now) }
        now = time
        (trail, doubtful, since, vehicle) = ([], [], [:], nil)
        for date in [\Self.phaseSince, \.newsAt, \.progress.measuredAt] { self[keyPath: date] = min(self[keyPath: date], now) }
        for date in [\Self.coarseAt, \.atStopSince, \.placingSince, \.proposedAt] {
            self[keyPath: date] = self[keyPath: date].map { min($0, now) }
        }
        progress.entry?.at = now
        reroutes = reroutes.map { min($0, now) }
        search?.madeAt = now
        question?.askedAt = now
    }

    private mutating func advance() {
        switch phase {
        case .ready: advanceReady()
        case .walk: advanceWalk()
        case .wait: advanceWait()
        case .board: advanceBoard()
        case .ride: advanceRide()
        case .off: advanceOff()
        case .done: break
        }
    }

    mutating func enter(_ phase: Phase, leg: Int? = nil) {
        if let leg, leg != self.leg {
            self.leg = leg
            (progress, skippedExit) = (Progress(), nil)
            // The change is over.
            if let change, change.ride <= rideIndex ?? leg { self.change = nil }
        }
        (self.phase, phaseSince) = (phase, now)
        (progress.entry, progress.courseAhead) = (nil, nil)
        (since, marks, fastCount, question) = ([:], [], 0, nil)
    }

    /// Whether a condition has been true for so long, without a break.
    mutating func holds(_ condition: Condition, _ isTrue: Bool, for time: TimeInterval) -> Bool {
        guard isTrue else {
            since[condition] = nil
            return false
        }
        let start = since[condition] ?? now
        since[condition] = start
        return seconds(since: start) >= time
    }
}
