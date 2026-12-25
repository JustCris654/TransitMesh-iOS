import Domain
import Foundation

// On board, and off at the right stop.

extension Guide {
    mutating func advanceRide() {
        if isPastJoint { return stayOn(isPast: true) }
        if checkOffRoute() { return }
        if hasLeftEarly() { return lose(.early) }
        if loss == .early, hasWalkedOn { return ride(after: leg) == nil ? finish() : getOff() }
        if loss != nil || !isTimeToGetOff { return }
        if goesOn(after: leg) { return stayOn() }
        let along = rideAlong
        enter(.off)
        // After a stretch without a signal the stop can be here already, or gone.
        if along > track.alightAlong - Settings.offHere, hasSignal { return }
        if !isOnLine { marks.insert(.toldByClock) }
        tellNextOff()
    }

    /// Off the line of this ride and on that of the next, which is the same train: no position came at the stop between the
    /// two.
    private var isPastJoint: Bool {
        guard let fix, hasSignal, isOffLine, goesOn(after: leg) else { return false }
        let next = tracks[leg + 1]
        let found = next.path.nearest(to: fix.coordinate, from: next.boardAlong, to: next.alightAlong)
        return next.isExact && found.beside <= besideLimit && found.along > next.boardAlong
    }

    /// The next ride is the same train: it takes over at the stop between the two.
    private mutating func stayOn(isPast: Bool = false) {
        say(.stayOn(exit.stop), once: .stayOn(rideKey(leg)))
        if !isPast, rideAlong < track.alightAlong - Settings.offHere { return }
        let lag = progress.lag
        enter(.ride, leg: leg + 1)
        progress.lag = lag
        if let fix, hasSignal { follow(fix) }
    }

    /// The alert to get off, and once more at the last stop before when it came a stop earlier.
    mutating func tellNextOff() {
        // Of this leg, not of a ride that goes on from it.
        let (exit, isSure) = (Exit(stop: currentLeg.to, stopsLeft: stopsLeft), isOnLine)
        if exit.stopsLeft > 1 {
            said.insert(.early(stopKey))
        } else if said.remove(.early(stopKey)) != nil {
            // Not when the stop is here already.
            if rideAlong >= track.alightAlong - Settings.offHere { return }
            return say(.lastStop(exit, isSure: isSure), once: .lastStop(stopKey, isSure: isSure))
        }
        say(.nextOff(exit, isSure: isSure), once: .nextOff(stopKey, isSure: isSure))
    }

    /// The one safety net: away from the line of the ride, or back along it, at the speed of a vehicle.
    mutating func checkOffRoute() -> Bool {
        let isBack = progress.along.map { progress.furthest - $0 >= Settings.backwards } ?? false
        let isOff = isOffLine || isBack
        let isSure = isFast() && isSurelyRiding(leg)
        // Under way on the line again, also after a jam that looked like a walk. Who has said that they are off is on foot, until
        // they have gone on along the line since then as nobody walks.
        let hasGoneOn = progress.entry.map { (progress.along ?? 0) - $0.along >= Settings.leftStop } ?? false
        if !isOff, loss == .early ? isSure && hasGoneOn : loss == .offRoute && isFast() { endLoss() }
        guard holds(.offRoute, isOff && isSure, for: Settings.offRouteTime), hasPositions(since: .offRoute) else {
            return false
        }
        if loss != nil || seconds(since: phaseSince) < Settings.offRouteAfter { return false }
        say(.offRoute)
        lose(.offRoute)
        return true
    }

    /// On foot beside the line, near a stop that is not the right one.
    private mutating func hasLeftEarly() -> Bool {
        let track = track
        let isNearStop =
            fix.map { fix in
                track.stops[track.board..<track.alight].contains {
                    $0.coordinate.distance(to: fix.coordinate) <= Settings.leftEarlyStop
                }
            } ?? false
        let isOnFoot = isWalking && track.isExact && beside > Settings.leftEarlyBeside && isNearStop
        guard holds(.leftEarly, isOnFoot, for: Settings.leftEarlyTime), loss == nil, let start = since[.leftEarly], let fix,
            let first = trail.first(where: { $0.at >= start })
        else { return false }
        return first.coordinate.distance(to: fix.coordinate) >= Settings.leftEarlyWay
    }

    /// When the vehicle leaves the stop before. On a long hop only once little time is left, and before a very short one a
    /// stop earlier.
    var isTimeToGetOff: Bool {
        let (track, along) = (track, rideAlong)
        let before = track.stops[track.board..<track.alight].filter { !$0.isSkipped }
        let last = before.last ?? track.stops[track.board]
        // The higher of the speed now and of the whole ride: a vehicle that stands will move again.
        let average = progress.entry.map { (along - $0.along) / max(1, seconds(since: $0.at)) } ?? 0
        let speed = max(vehicleSpeed, average, speed(over: Settings.longSpeedWindow) ?? 0)
        let isShortHop = (track.alightAlong - last.along) / min(speed, Settings.shortHopSpeed) < Settings.shortHop
        let from = isShortHop ? before.dropLast().last ?? last : last
        if along < from.along + Settings.passedStop { return false }
        let left = hasSignal ? (track.alightAlong - along) / speed : seconds(until: arrival(of: leg))
        let mode = currentLeg.mode
        return left <= (mode == .bus || mode == .tram ? Settings.nextOff : Settings.nextOffSlow)
    }

    mutating func advanceOff() {
        // The alert came by the clock: from now on the position says when it is time.
        if marks.contains(.toldByClock), isOnLine, loss == nil {
            // Heard again only when it was a stop too early: rare positions and the clock can take turns.
            if case .nextOff(let exit, _) = alert, exit.stopsLeft < stopsLeft { takeBackExit() } else { endExitAlert() }
            return enter(.ride)
        }
        // The alert came a stop earlier: the vehicle leaves the last one before theirs now.
        if said.contains(.early(stopKey)), loss == nil, stopsLeft == 1 { tellNextOff() }
        // Still on board after the stop that was named instead.
        if case .passed(let next) = loss, isOnLine, isOnTheMove,
            progress.along ?? 0 >= (next?.along ?? .infinity) + Settings.passedStop
        {
            loseStop()
        }
        if loss?.isPassed == true { return takeBackPassed() }
        guard let fix, hasSignal, loss == nil, !checkPassed() else { return }
        let stop = currentLeg.to
        let distance = fix.coordinate.distance(to: stop.coordinate)
        if distance <= Settings.offHere || (isOnLine && progress.along ?? 0 >= track.alightAlong - Settings.offHere) {
            marks.insert(.reachedExit)
            // After a stretch without a signal the stop can be well behind.
            if isAtExit { say(.offHere(stop, turns: firstTurns), once: .offHere(stopKey)) }
        }
        // Beside the line after the time of the arrival: got off while there was no signal.
        if !isOnLine, !isFast(), now >= arrival(of: leg) { marks.insert(.reachedExit) }
        guard marks.contains(.reachedExit) else { return }
        if distance <= Settings.atDoor { marks.insert(.reachedDoor) }
        if hasGotOff(fix, distance: distance) { getOff() }
    }

    /// "Hai passato la tua fermata" was wrong when good positions are at the stop after all. And who goes like a walker for a
    /// while is on foot: off since then, or since long before.
    private mutating func takeBackPassed() {
        guard let fix, hasSignal else { return }
        let isSlow = fix.accuracy <= Settings.goodAccuracy && !isFast()
        let isAtStop = fix.coordinate.distance(to: currentLeg.to.coordinate) < Settings.passed
        if holds(.backAtStop, isSlow && isAtStop, for: Settings.passedTime), hasPositions(since: .backAtStop) {
            said.remove(.passed(stopKey))
            return endLoss()
        }
        guard holds(.onFoot, isSlow && isWalking, for: Settings.leftEarlyTime) else { return }
        let isOnNextWalk =
            leg + 1 < journey.legs.count && journey.legs[leg + 1].mode == .walk
            && tracks[leg + 1].path.nearest(to: fix.coordinate).beside <= Settings.offPath
        if isOnNextWalk { getOff() } else { getOffElsewhere() }
    }

    /// After a stop that was passed: on foot from here, if that is not too far, unless something else is much faster.
    mutating func getOffElsewhere() {
        if let fix { walkOn(from: fix.coordinate) }
        getOff()
        if loss == nil, currentLeg.mode == .walk { searchOtherWays() }
    }

    /// Of who got off somewhere else: they can walk to the next ride, or to the end, all the same.
    private var hasWalkedOn: Bool {
        // Just after "Sono sceso" nothing tells yet whether the vehicle goes on with them.
        let isKnown = vehicleSpeedNow() != nil || seconds(since: phaseSince) > Settings.gap
        guard let placeNow, isKnown, !isFast() else { return false }
        if let next = ride(after: leg) {
            return placeNow.distance(to: journey.legs[next].from.coordinate) <= Settings.nearStop
        }
        return placeNow.distance(to: journey.legs[journey.legs.count - 1].to.coordinate) <= Settings.arrived
    }

    private mutating func hasGotOff(_ fix: Fix, distance: Double) -> Bool {
        // Where the line ends at this stop, the distance from the line is that from the stop.
        let aside = fix.accuracy <= Settings.goodAccuracy ? Settings.gotOff : besideLimit
        let isAside =
            distance >= aside && (beside >= aside || progress.along ?? 0 <= progress.furthest - aside)
        let hasLeft = holds(.aside, isAside && !isFast(), for: Settings.gotOffAsideTime)
        // Before the stop a vehicle that crawls moves like a walker.
        let isOnFoot = holds(
            .onFoot, distance >= Settings.gotOff && isWalking,
            for: marks.contains(.reachedDoor) ? Settings.gotOffWalkTime : Settings.leftEarlyTime)
        let isStanding = holds(
            .standing, distance <= Settings.nearStop, for: isChangeHere ? Settings.sameStopTime : Settings.gotOffStillTime)
        return hasLeft || isOnFoot || isStanding
    }

    /// The next ride leaves from this stop, or from one beside it.
    private var isChangeHere: Bool {
        guard let next = ride(after: leg) else { return false }
        return journey.legs[next].from.coordinate.distance(to: currentLeg.to.coordinate) <= Settings.sameStop
    }

    mutating func getOff() {
        // Who is seen on the vehicle after all hears it again.
        said.remove(.passed(stopKey))
        guard leg + 1 < journey.legs.count else { return finish() }
        let next = journey.legs[leg + 1]
        // After another stop than that of the plan, the next ride can be far from here: then on the way back to it.
        let isFar = placeNow.map { isAway($0, from: next.from.coordinate, of: next) } ?? false
        enter(next.ride == nil || isFar ? .walk : .wait, leg: leg + 1)
        toldDeparture = nil
        (progress.waitingAt, atStopSince) = (next.from.coordinate, now)
        startHere()
        // From another stop than that of the plan the walk can be too long for anybody.
        if next.mode == .walk, next.path.isEmpty, walkLeft > Settings.startMax { lose(.missed) }
    }

    /// Still on the vehicle past the stop to get off at. On foot too: getting off can be seen where it did not happen.
    mutating func checkPassed() -> Bool {
        let index = phase == .off ? leg : leg - 1
        guard index >= 0, journey.legs[index].ride != nil, let fix, loss == nil else { return false }
        // Who has gone so far along the path of the walk is off.
        if currentLeg.mode == .walk, progress.along ?? 0 >= Settings.passed { return false }
        let track = tracks[index]
        let alight = track.alightAlong
        // Where the line comes to the stop and leaves it by the same road, the progress so far tells the two apart.
        let isBefore = phase == .off && isOnLine && progress.along ?? 0 < alight
        func place(_ fix: Fix) -> Projection {
            track.path.nearest(to: fix.coordinate, from: alight, to: alight + Settings.passedReach)
        }
        let found = place(fix)
        // Where the line ends at this stop, whoever was there and is still on the vehicle is past it.
        let isLineOver = track.alight == track.stops.count - 1
        let isPast =
            isLineOver
            ? phase == .off && marks.contains(.reachedExit)
            : found.along - alight >= Settings.passed && (!track.isExact || found.beside <= Settings.besideLine)
        let isUnderWay =
            isPast && !isBefore && isOnTheMove && isSurelyRiding(index)
            && fix.coordinate.distance(to: journey.legs[index].to.coordinate) >= Settings.passed
            // Who got off after their stop can take a vehicle back on the same road.
            && (phase == .off || stretch(Settings.speedWindow).map { place($0.first).along <= found.along } ?? false)
        guard holds(.passed, isUnderWay, for: isBoat(index) ? Settings.boatPassedTime : Settings.passedTime),
            // One coarse position is not enough.
            let start = since[.passed], fix.accuracy <= Settings.goodAccuracy || fix.at > start
        else { return false }
        if phase == .walk { enter(.off, leg: index) }
        (progress.along, progress.measuredAt, progress.furthest) = (found.along, fix.at, found.along)
        loseStop()
        if case .passed(let next) = loss { say(.passed(next: next?.name), once: .passed(stopKey)) }
        return true
    }

    /// Past the stop: the next one where there is still time to press the button, and the way from there.
    mutating func loseStop() {
        let next = nextStop.map { Loss.NextStop(name: track.stops[$0].name, along: track.stops[$0].along) }
        lose(.passed(next: next))
    }
}
