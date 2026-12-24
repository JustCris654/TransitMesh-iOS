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

    mutating func arriveAtStop(_ index: Int, at place: Coordinate) {
        enter(.wait, leg: index)
        if let givenUp, isGivenUpAtStop(of: index), !givenUp.wasSeen, now < givenUp.leg.departure.best.instant {
            // They were faster than their pace has told.
            takeBack(givenUp)
            forgetOtherWays()
        } else if loss == .missed, canStillCome(index) {
            loss = nil
        }
        (progress.waitingAt, atStopSince) = (place, now)
        // The walk here is not the start of a ride.
        trail = trail.suffix(1)
        let stop = currentLeg.from
        say(.atStop(stop, named(index)), once: .atStop(leg: index, stop.stop))
    }

    mutating func advanceWait() {
        let index = leg
        followRide(index)
        if checkBoarding(index) { return }
        let away =
            if let fix, let place = progress.waitingAt, hasSignal { fix.coordinate.distance(to: place) } else { 0.0 }
        let isAway = away > (currentLeg.mode == .rail ? Settings.platform : Settings.away)
        if holds(.away, isAway && !isFast(), for: Settings.awayTime) { return enter(.walk) }
        tellArrival(index)
        guard let fix, !isAway, !mayBeAboard else { return }
        if let vehicle, hasVehiclePassed(index), fix.at > vehicle.measuredAt { return replaceRide(index, .gone) }
        let isStillComing = vehicle.map { $0.along < tracks[index].boardAlong } ?? false
        if !isStillComing, now >= departure(of: index) + Settings.goneAfter {
            passOver(index)
        } else if now < departure(of: index), loss == nil, isWayNeeded, !isChangeLost {
            // They can take it after all, or its feed says now that it is late.
            forgetOtherWays()
        }
    }

    /// The time of a ride is long past, and nobody has seen it pass. The next departure takes its place. Without one the
    /// traveller goes on waiting: the timetable alone does not take the last bus away. Other ways are looked for all the
    /// same.
    private mutating func passOver(_ index: Int) {
        if loss != nil { return }
        if nextDeparture(after: index, ready: earliestAtStop) != nil {
            replaceRide(index, .overdue)
        } else if !isWayNeeded {
            searchJourney(before: nil)
        }
    }

    /// A ride that was given up because of the timetable. Not one that its feed has at the stop at that time.
    private func canStillCome(_ index: Int) -> Bool {
        !isCanceled(index) && !hasVehiclePassed(index)
            && (now < departure(of: index) || journey.legs[index].ride?.state != .live)
    }

    /// Where the source places the vehicle, it must have reached the stop before. Else the time decides.
    mutating func tellArrival(_ index: Int) {
        let (departure, track) = (departure(of: index), tracks[index])
        guard now >= departure - Settings.arriving, loss == nil else { return }
        if let vehicle {
            guard vehicle.along >= track.stops[max(0, track.board - 1)].along - Settings.passedStop else { return }
        } else {
            guard now < departure + Settings.arriving else { return }
        }
        say(.arriving(named(index)), once: .arriving(timeKey(index)))
    }

    /// A ride is never given up for someone on the move, that is probably the ride itself, nor without a signal or just after
    /// a pause.
    private var mayBeAboard: Bool { fastCount > 0 || speed(over: Settings.footWindow) == nil }

    func hasVehiclePassed(_ index: Int) -> Bool {
        guard index == rideIndex, let vehicle else { return false }
        return vehicle.least > tracks[index].boardAlong + Settings.vehicleGone
    }

    /// Canceled, or moved by some minutes.
    mutating func followRide(_ index: Int) {
        if isCanceled(index) { return replaceRide(index, .canceled) }
        let departure = departure(of: index)
        // Back to the timetable is no news of the vehicle.
        let told = journey.legs[index].ride?.state == .timetable ? departure : toldDeparture ?? departure
        toldDeparture = told
        if abs(departure.timeIntervalSince(told)) < Settings.delay { return }
        toldDeparture = departure
        say(.delay(named(index)))
    }

    /// On foot: too far to be at the stop in time, or the vehicle has gone.
    mutating func checkMissed(_ index: Int) -> Bool {
        guard let fix, !mayBeAboard, !isGoingAlong(index, fix) else { return false }
        let left = seconds(until: departure(of: index))
        let leg = journey.legs[index]
        let isFar =
            fix.coordinate.distance(to: leg.from.coordinate) > (leg.mode == .rail ? Settings.platform : Settings.missedFrom)
        let isTooFar = isFar && walkLeft / Settings.hurrySpeed > left + Settings.missedGrace
        if isTooFar || hasVehiclePassed(index) {
            replaceRide(index, .missed)
            return true
        }
        // Beside the stop, as good as at it.
        if left < -Settings.goneAfter { passOver(index) }
        return false
    }
}
