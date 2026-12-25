import Domain
import Foundation

// From the stop, or from the way to it, onto the vehicle.

extension Guide {
    /// At the speed of a vehicle, or past the stop and on along the line. On the way to the stop, only on that line.
    mutating func checkBoarding(_ index: Int) -> Bool {
        guard let fix, hasSignal, !isOnPlatform(index) else { return false }
        let place = place(of: fix, onRide: index)
        let isMoving = phase == .wait ? isOnTheMove : !place.isBeside && place.ridden > 0 && isRiding(index)
        let stop = progress.waitingAt ?? tracks[index].stops[tracks[index].board].coordinate
        let isAway = place.ridden >= Settings.leftStop && fix.coordinate.distance(to: stop) >= Settings.leftStop
        guard isMoving || (phase != .ready && isAway && isGoingAlong(index, fix)) else { return false }
        let waitingAt = progress.waitingAt
        enter(.board, leg: index)
        takeLateOne()
        progress.waitingAt = waitingAt
        follow(fix)
        return true
    }

    /// A platform goes on for hundreds of metres along the line: before the departure only the speed of a train, for some
    /// seconds, is one.
    private func isOnPlatform(_ index: Int) -> Bool {
        journey.legs[index].mode == .rail && !hasDeparted(index)
            && (speed(over: Settings.footWindow) ?? 0) < Settings.trainSpeed
    }

    /// Where a position is on a ride to come: metres after its stop, and whether it is beside the line.
    private func place(of fix: Fix, onRide index: Int) -> (ridden: Double, isBeside: Bool) {
        let track = tracks[index]
        let board = track.boardAlong
        // After the departure the vehicle can be anywhere on its way.
        let to = hasDeparted(index) ? track.alightAlong : board + Settings.boardingReach
        let found = track.path.pass(of: fix.coordinate, from: board - Settings.follow, to: to, around: board)
        return (found.along - board, track.isExact && found.beside > Settings.besideLine)
    }

    /// Metres a second along the line of a ride to come, below zero towards the stop.
    private func lineSpeed(_ index: Int, over time: TimeInterval) -> Double? {
        stretch(time).map {
            (place(of: $0.last, onRide: index).ridden - place(of: $0.first, onRide: index).ridden) / $0.time
        }
    }

    /// Whether somebody goes on along the line after the departure, also in a jam. The first positions after a pause do not
    /// say it yet: maybe. Not of who has just said that they are off, nor where the vehicle was long ago: they are on foot.
    func isGoingAlong(_ index: Int, _ fix: Fix) -> Bool {
        let (track, place) = (tracks[index], place(of: fix, onRide: index))
        guard hasDeparted(index), !place.isBeside,
            track.lag(at: track.boardAlong + place.ridden, now: fix.at) < Settings.latest
        else { return false }
        let hasJustSaidOff = marks.contains(.saidOff) && seconds(since: phaseSince) < Settings.jamWindow
        return lineSpeed(index, over: Settings.jamWindow).map { $0 >= Settings.minWalkSpeed }
            ?? (question == nil && !hasJustSaidOff)
    }

    /// Whether somebody who was not seen at the stop goes along the line as its vehicle does.
    private func isRiding(_ index: Int) -> Bool {
        if isBoat(index) {
            return hasDeparted(index) && (lineSpeed(index, over: Settings.boatWindow) ?? 0) >= Settings.boatSpeed
        }
        return isOnTheMove && (lineSpeed(index, over: Settings.speedWindow) ?? 0) >= Settings.vehicleSpeed
    }

    /// By the best known time, with some margin. From its own time on, a ride given up can come at any moment.
    private func hasDeparted(_ index: Int) -> Bool { isDue(index) || lateRide(at: index) != nil }

    func isDue(_ index: Int) -> Bool { isDue(journey.legs[index]) }

    private func isDue(_ leg: Leg) -> Bool { now >= leg.departure.best.instant - Settings.earlyDeparture }

    private func lateRide(at index: Int) -> GivenUpRide? {
        givenUp.flatMap { isGivenUpAtStop(of: index) && isDue($0.leg) ? $0 : nil }
    }

    func isGivenUpAtStop(of index: Int) -> Bool {
        givenUp.map { $0.leg.from.stop == journey.legs[index].from.stop } ?? false
    }

    /// Well before the departure that took its place, the vehicle that comes is the one given up.
    mutating func takeLateOne() {
        if let late = lateRide(at: leg), !isDue(leg) { takeBack(late) }
    }

    mutating func takeBack(_ given: GivenUpRide) {
        (journey.legs[leg], tracks[leg]) = (given.leg, given.track)
        progress = Progress()
        (givenUp, vehicle, toldDeparture) = (nil, nil, departure(of: leg))
    }

    mutating func advanceBoard() {
        let (track, isDue) = (track, isDue(leg))
        let ridden = isOffLine ? 0 : progress.along.map { $0 - track.boardAlong } ?? 0
        // A boat is across the canal before anything else tells it from a walker: who is at the stop to get off at came with
        // it.
        if let fix, isDue, ridden >= Settings.leftStop,
            fix.coordinate.distance(to: track.stops[track.alight].coordinate) <= Settings.offHere
        {
            return getOnBoard()
        }
        let isAtSpeed =
            if isBoat(leg) {
                isOnBoat
            } else {
                // Before its time, only what no error of the positions explains.
                isOnTheMove && (hasDeparted(leg) ? isFast(over: Settings.boardedWindow) : isSurelyRiding(leg))
            }
        if ridden >= Settings.boarded, isAtSpeed { return getOnBoard() }
        // The signal went while the vehicle was on its way: the clock goes on from there.
        if ridden >= Settings.leftStop, isOnTheMove, isDue, !hasSignal { return getOnBoard() }
        if checkOffRoute() { return }
        // A ride of one short stop is over before it is sure that the traveller is on board. Nobody walks this fast for so
        // long.
        let isRidden =
            ridden >= Settings.leftStop && (speed(over: Settings.footWindow) ?? 0) >= Settings.vehicleSpeed
        if isRidden, isDue, isTimeToGetOff, !goesOn(after: leg) {
            marks.insert(.toldBeforeBoarding)
            tellNextOff()
        }
        if fastCount == 0 {
            followRide(leg)
            // Only for who is at the stop.
            if ridden < Settings.leftStop { tellArrival(leg) }
        }
        let patience = ridden >= Settings.boarded ? Settings.boardingFarTime : Settings.boardingTime
        if seconds(since: phaseSince) < patience || !hasSignal || isFast() { return }
        // Not on the move for a while: it was a bad position, or a walk.
        enter(.wait)
        progress.waitingAt = progress.waitingAt ?? track.stops[track.board].coordinate
        // One that was given up before gives way again.
        if said.contains(.givenUp(rideKey(leg))) { passOver(leg) }
    }

    /// Nobody sees a traveller underground, from the way down to the street: by the clock they are on the train that has left,
    /// or on the next one, else the alert to get off would not come. The first position looks again from where they were.
    mutating func boardUnderground() {
        // Also of who was told that they do not make it, and went down all the same.
        guard loss == nil || loss == .missed, let index = ride(after: isAboard ? leg : leg - 1), isUnderground(index),
            !isCanceled(index), notOn != rideKey(index), now >= departure(of: index) + Settings.arriving
        else { return }
        // On the way to the first ride only a position tells that they are coming. Of who has not left, that they are there.
        let isSeen = progress.along != nil || fixOfPhase != nil
        if phase == .walk, ride(before: leg) == nil, !isSeen { return }
        let stop = journey.legs[index].from.coordinate
        if phase == .ready, fixOfPhase.map({ $0.coordinate.distance(to: stop) > Settings.missedFrom }) ?? true { return }
        // When they can be at the stop. Who has just said that they still wait there takes the next train.
        let ready =
            switch phase {
            case .ride, .off: arrival(of: leg) + walk(after: leg)
            case .wait: atStopSince ?? now
            // Past the stop already.
            case .board: departure(of: index)
            case .ready, .walk, .done: walkEnd
            }
        if ready > departure(of: index) + Settings.arriving { return takeNextUnderground(index, ready: ready) }
        let before = Guess(phase: phase, leg: leg, progress: progress)
        let options = [Placement(phase: .ride, leg: index), Placement(phase: .wait, leg: index)]
        settle(options[0], waitingAt: nil)
        guess = guess ?? before
        question = Question(askedAt: now, options: options, isClear: true)
    }

    /// Positions that are too coarse to follow somebody can still say that they are not on the train that has left: all of
    /// them for a while, because one can always be wrong.
    mutating func noteAbsence(_ fix: Fix) {
        guard let index = rideIndex, isUnderground(index), fix.at >= departure(of: index), fix.at <= arrival(of: index)
        else { return }
        let track = tracks[index]
        let found = track.path.nearest(to: fix.coordinate, from: track.boardAlong, to: track.alightAlong)
        let isElsewhere = found.beside > besideLimit(of: index, for: fix)
        guard holds(.absent, isElsewhere, for: Settings.absentTime) else { return }
        notOn = rideKey(index)
        // The clock alone had put them on it. On a ride before it they can have been.
        guard isAboard, let guess else { return }
        guard let before = ride(before: index), guess.leg <= before else { return takeBack(guess) }
        enter(.off, leg: before)
        getOff()
    }

    /// Trains have a number, and most of their stations a signal.
    private func isUnderground(_ index: Int) -> Bool {
        journey.legs[index].mode == .rail && journey.legs[index].ride?.trainNumber == nil
    }

    /// Who walks along the canal is little slower than a boat. Before its time, only what no walker does counts.
    private var isOnBoat: Bool {
        (sureSpeed(over: Settings.boardedBoatWindow) ?? 0)
            >= (hasDeparted(leg) ? Settings.boardedBoatSpeed : Settings.maxWalkSpeed)
    }

    mutating func getOnBoard(isTold: Bool = true) {
        takeLateOne()
        enter(.ride)
        vehicle = nil
        // The last ride has come after all.
        if isWayNeeded, !isRestLost { forgetOtherWays() }
        startHere()
        if isTold { say(.boarded(named(leg), exit), once: .boarded(rideKey(leg))) }
    }
}
