import Domain
import Foundation

// At the stop, and whether the ride can still be taken.

extension Guide {
    mutating func checkAtStop(_ index: Int) -> Bool {
        guard let fix, hasSignal else { return false }
        let stop = journey.legs[index].from
        let lastTwo = trail.suffix(2)
        let near = min(Settings.nearStop, max(Settings.atStop, fix.accuracy))
        func isWithin(_ metres: Double) -> Bool {
            lastTwo.count == 2 && lastTwo.allSatisfy { $0.coordinate.distance(to: stop.coordinate) <= metres }
        }
        // The path can pass the stop and come back to it from a crossing.
        let isAt = isWithin(Settings.atStopSure) || (isWithin(near) && !hasWayRound(near: near))
        if !isAt {
            let standsNear = fix.coordinate.distance(to: stop.coordinate) <= Settings.nearStop && isStill
            guard holds(.atStop, standsNear, for: Settings.nearStopStillTime) else { return false }
        }
        arriveAtStop(index, at: stop.coordinate)
        return true
    }

    /// On the way to a stop the traveller is asked for a tap only when the guide may not see the arrival by itself.
    mutating func offerAtStop() {
        guard phase == .ready || phase == .walk, let index = rideIndex else { return }
        // The first position after the start can take some seconds.
        let isUnseen =
            seconds(since: fix?.at ?? phaseSince) > Settings.noSignal || (fix?.accuracy ?? 0) > Settings.goodAccuracy
        let ride = journey.legs[index]
        let isNear = placeNow.map { !isAway($0, from: ride.from.coordinate, of: ride) } ?? false
        // Where the path turns back, who walks gets nowhere as the crow flies.
        let isStanding = stretch(Settings.standingWindow).map {
            max($0.way, ($0.last.along ?? 0) - ($0.first.along ?? .infinity)) < Settings.stillSpeed * $0.time
        }
        let hasStoodNear = holds(.standsNearStop, isNear && isStanding == true, for: Settings.nearStopStillTime)
        if isUnseen || hasStoodNear { marks.insert(.offersAtStop) }
        // After a gap in the signal it takes some positions to know whether they still stand there.
        let isSeen = !isUnseen && (!isNear || isStanding == false)
        if holds(.seesArrival, isSeen, for: Settings.atStopOffered) { marks.remove(.offersAtStop) }
    }

    mutating func arriveAtStop(_ index: Int, at place: Coordinate) {
        enter(.wait, leg: index)
        // They were on another vehicle, and are back.
        if loss == .offRoute { endLoss() }
        if let givenUp, isGivenUpAtStop(of: index), !givenUp.wasSeen, now < givenUp.leg.departure.best.instant {
            // They were faster than their pace has told.
            takeBack(givenUp)
            endLoss()
        } else if loss == .missed, canStillCome(index) {
            if now < departure(of: index) { endLoss() } else { loss = nil }
        } else if loss == .missed, nextDeparture(after: index, ready: now) != nil {
            // Too far away to say so before.
            loss = nil
            replaceRide(index, .missed)
        }
        (progress.waitingAt, atStopSince) = (place, now)
        // The walk here is not the start of a ride.
        trail = trail.suffix(1)
        let stop = currentLeg.from
        if loss == nil, !isTooLate(index, since: now) {
            countAgain(index)
            say(.atStop(stop, named(index)), once: .atStop(leg: index, stop.stop))
        }
    }

    mutating func advanceWait() {
        let index = leg
        followRide(index)
        if checkBoarding(index) { return }
        let isAway =
            if let placeNow, let stop = progress.waitingAt { isAway(placeNow, from: stop, of: currentLeg) } else { false }
        if holds(.away, isAway && !isFast(), for: Settings.awayTime) { return enter(.walk) }
        tellArrival(index)
        guard let fix, !isAway, !mayBeAboard else { return }
        if let vehicle, hasVehiclePassed(index), fix.at > vehicle.measuredAt { return replaceRide(index, .gone) }
        let isOverdue = !isVehicleComing(index) && now >= departure(of: index) + Settings.goneAfter
        if isOverdue || isTooLate(index, since: atStopSince ?? now) {
            passOver(index)
        } else if now < departure(of: index), loss == nil {
            // They can take it after all, or its feed says now that it is late.
            countAgain(index)
            if isWayNeeded { endLoss() }
        }
    }

    /// They wait for a ride that they were told to miss: what happens to it is news again.
    private mutating func countAgain(_ index: Int) { said.remove(.givenUp(rideKey(index))) }

    /// Farther from where somebody waits for a ride than the stop or the station reaches.
    func isAway(_ place: Coordinate, from stop: Coordinate, of ride: Leg) -> Bool {
        place.distance(to: stop) > (ride.mode == .rail ? Settings.platform : Settings.away)
    }

    /// The time of a ride is long past, and nobody has seen it pass. The next departure takes its place. Without one, who
    /// was there in time goes on waiting: the timetable alone does not take the last bus away. Other ways are looked for all
    /// the same.
    mutating func passOver(_ index: Int) {
        if loss != nil { return }
        if nextDeparture(after: index, ready: earliestAtStop) != nil {
            replaceRide(index, .overdue)
        } else if isTooLate(index, since: phase == .wait ? atStopSince ?? now : now) {
            replaceRide(index, .missed)
        } else if !isWayNeeded {
            searchJourney(before: nil)
        }
    }

    /// A ride that was given up because of the timetable. Not one that its feed has at the stop at that time.
    private func canStillCome(_ index: Int) -> Bool {
        !isCanceled(index) && !hasVehiclePassed(index)
            && (now < departure(of: index)
                || (journey.legs[index].ride?.state != .live && !isTooLate(index, since: now)))
    }

    /// Whether who is at the stop since then came too late, also for a ride that is late itself: nobody waits half an hour for
    /// it, nor more than a minute for one that they were told to lose.
    func isTooLate(_ index: Int, since time: Date) -> Bool {
        !isVehicleComing(index)
            && time >= departure(of: index) + (lostChange == rideKey(index) ? Settings.arriving : Settings.latest)
    }

    /// Where the source places the vehicle, it must have reached the stop before. Else the time decides.
    mutating func tellArrival(_ index: Int) {
        let (left, track) = (untilArrival(of: index), tracks[index])
        let isNear =
            if let vehicle {
                vehicle.along >= track.stops[max(0, track.board - 1)].along - Settings.passedStop
            } else {
                now < departure(of: index) + Settings.arriving
            }
        guard loss == nil, left > 0 || isNear else { return }
        say(.arriving(named(index)), once: .arriving(timeKey(index)), after: left)
    }

    /// Seconds until the vehicle can be said to arrive.
    func untilArrival(of index: Int) -> TimeInterval { seconds(until: departure(of: index)) - Settings.arriving }

    /// A ride is never given up for someone on the move, that is probably the ride itself, nor without a signal or just after
    /// a pause.
    private var mayBeAboard: Bool { fastCount > 0 || speed(over: Settings.footWindow) == nil }

    private func isVehicleComing(_ index: Int) -> Bool {
        guard index == rideIndex, let vehicle else { return false }
        return vehicle.along < tracks[index].boardAlong
    }

    func hasVehiclePassed(_ index: Int) -> Bool {
        guard index == rideIndex, let vehicle else { return false }
        return vehicle.least > tracks[index].boardAlong + Settings.vehicleGone
    }

    /// Canceled, or moved by some minutes.
    mutating func followRide(_ index: Int) {
        if let refusal = refusal(of: index) { return replaceRide(index, refusal) }
        let departure = departure(of: index)
        // Back to the timetable is no news of the vehicle.
        let told = journey.legs[index].ride?.state == .timetable ? departure : toldDeparture ?? departure
        toldDeparture = told
        if abs(departure.timeIntervalSince(told)) < Settings.delay { return }
        toldDeparture = departure
        // So late that they can take it after all.
        if loss == .missed { restore(index) }
        say(.delay(named(index)))
    }

    /// On foot: too far to be at the stop in time, or the vehicle has gone.
    mutating func checkMissed(_ index: Int) -> Bool {
        guard let fix, !mayBeAboard, !isGoingAlong(index, fix) else { return false }
        if isTooFar(from: journey.legs[index], walk: walkLeft) || hasVehiclePassed(index) {
            replaceRide(index, .missed)
            return true
        }
        // Beside the stop, as good as at it.
        if seconds(since: departure(of: index)) > Settings.goneAfter { passOver(index) }
        return false
    }

    /// Whether so many metres are too much for a ride, also in a hurry. Not for who is at its stop.
    func isTooFar(from ride: Leg, walk: Double) -> Bool {
        guard let fix else { return false }
        let isFar =
            fix.coordinate.distance(to: ride.from.coordinate) > (ride.mode == .rail ? Settings.platform : Settings.missedFrom)
        return isFar && walk / Settings.hurrySpeed > seconds(until: ride.departure.best.instant) + Settings.missedGrace
    }
}
