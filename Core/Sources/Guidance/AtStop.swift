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
        let isLeftBehind = hasVehiclePassed(index) && vehicle.map { fix.at > $0.measuredAt } ?? false
        let isStillComing = vehicle.map { $0.along < tracks[index].boardAlong } ?? false
        if isLeftBehind || (!isStillComing && now >= departure(of: index) + Settings.goneAfter) {
            replaceRide(index, .gone)
        }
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

    private func hasVehiclePassed(_ index: Int) -> Bool {
        vehicle.map { $0.least > tracks[index].boardAlong + Settings.vehicleGone } ?? false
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
        let isLongGone = left < -(isFar ? Settings.missedAfter : Settings.goneAfter)
        guard isTooFar || isLongGone || hasVehiclePassed(index) else { return false }
        replaceRide(index, .missed)
        return true
    }
}
