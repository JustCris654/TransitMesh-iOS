import Domain
import Foundation

// Leaving, and the way to the stop or to the destination.

extension Guide {
    mutating func advanceReady() {
        guard let index = rideIndex else { return enter(.walk) }
        followRide(index)
        if checkBoarding(index) || checkAtStop(index) { return }
        let hasMoved =
            if let origin, let fix { origin.distance(to: fix.coordinate) >= max(Settings.started, fix.accuracy) } else { false }
        // Of who was told to leave the first steps count: the first corner can be near.
        let isTold = said.contains(.leaveNow(timeKey(index)))
        let hasProgress =
            if let entry = progress.entry, let along = progress.along {
                along - entry.along >= (isTold ? Settings.leavingAlong : Settings.startedAlong)
            } else { false }
        let isLeaving = currentLeg.mode == .walk && (hasMoved || hasProgress)
        if holds(.started, isLeaving, for: isTold ? Settings.leavingTime : Settings.startedTime) { return enter(.walk) }
        if checkMissed(index) { return }
        if isLost { return }
        say(.leaveNow(named(index)), once: .leaveNow(timeKey(index)), after: seconds(until: leaveAt(for: index)))
    }

    mutating func advanceWalk() {
        if checkPassed() { return }
        guard let index = rideIndex else { return walkToDestination() }
        followRide(index)
        if checkBoarding(index) || checkAtStop(index) || checkMissed(index) || checkNotLeft() { return }
        let left = seconds(until: departure(of: index))
        let margin = margin(before: index)
        let best = max(progress.bestMargin ?? margin, margin)
        progress.bestMargin = best
        if abs(margin - (progress.shownMargin ?? .infinity)) >= Settings.marginStep { progress.shownMargin = margin }
        // A plan with little to spare is no news: a minute less than there was is, or a pace that does not make it. That of
        // the plan is only a guess.
        let isWorse = margin < best - Settings.lateRisk || margin < (ownPace == nil ? -Settings.lateRisk : 0)
        let isAtRisk = loss == nil && hasSignal && left > 0 && margin < Settings.lateRisk && isWorse
        if holds(.late, isAtRisk, for: Settings.lateRiskTime) {
            say(
                .lateRisk(named(index), minutes: wholeMinutes(left), metres: Int(walkLeft.rounded())),
                once: .lateRisk(timeKey(index)))
        }
        // Away from the stop for a while: there is no path back.
        if currentLeg.mode == .walk { followPath() }
    }

    private mutating func followPath() {
        tellTurn()
        checkPath()
    }

    /// Once, early enough for the pace, and with those that follow it at once. What was passed in the meantime is not told
    /// late.
    private mutating func tellTurn() {
        let corners = nextCorners
        guard let first = corners.first, let last = corners.last, last.index > progress.toldTurn ?? -1, isOnLine, !isTurningBack
        else { return }
        let ahead = min(Settings.turnMax, max(Settings.turnMin, pace * Settings.turnTime))
        if first.along - (progress.along ?? 0) > ahead { return }
        progress.toldTurn = last.index
        // The arrival has its own message.
        guard first.step.action != .arrive, !isQuiet, let turns = turns(corners) else { return }
        say(.turn(turns))
    }

    /// The first positions can wander like someone who starts to walk.
    private mutating func checkNotLeft() -> Bool {
        let isNearStart =
            leg == 0 && currentLeg.mode == .walk
            && fix.map { $0.coordinate.distance(to: currentLeg.from.coordinate) <= Settings.notLeft } ?? false
        let isStanding = speed(over: Settings.footWindow).map { $0 < Settings.minWalkSpeed } ?? false
        let isEarly = rideIndex.map { now < leaveAt(for: $0) } ?? false
        guard holds(.notLeft, isNearStart && isStanding && isEarly, for: Settings.notLeftTime) else { return false }
        enter(.ready)
        origin = fix?.coordinate
        return true
    }

    private mutating func walkToDestination() {
        // The stop was the destination: who got off has arrived, wherever they go now. That they did can be a guess.
        if currentLeg.distance == 0 {
            if question == nil, guess == nil { finish() }
            return
        }
        let distance = fix.map { hasSignal ? $0.coordinate.distance(to: goal.coordinate) : .infinity } ?? .infinity
        let isStanding = holds(
            .arrived, distance <= Settings.arrivedStill && isStill, for: Settings.arrivedStillTime)
        if (distance <= Settings.arrived && !hasWayRound(near: Settings.arrived)) || isStanding {
            finish()
        } else {
            followPath()
        }
    }

    mutating func finish() {
        enter(.done)
        forgetOtherWays()
        say(.arrived)
    }

    /// Left the path of a walk: a new one to the same place.
    private mutating func checkPath() {
        guard let fix, search == nil, loss == nil,
            reroutes.last.map({ seconds(since: $0) >= Settings.rerouteEvery }) ?? true
        else { return }
        let isOff = hasSignal && fix.accuracy <= Settings.goodAccuracy && isOffLine && !isFast()
        guard holds(.offPath, isOff, for: Settings.offPathTime), hasPositions(since: .offPath) else { return }
        let onFoot = JourneyOptions(avoided: Set(Mode.transit), pace: request.options.pace)
        search = Search(
            kind: .walk, request: JourneyRequest(origin: fix.coordinate, destination: goal.coordinate, options: onFoot),
            madeAt: now)
    }

    /// Near the end of the walk as the crow flies, but not on the path: there is a corner, a bridge or a railway between.
    func hasWayRound(near distance: Double) -> Bool {
        guard currentLeg.mode == .walk, let along = progress.along, isOnLine else { return false }
        if let corner = nextCorners.first, corner.step.action != .arrive { return true }
        return track.path.length - along > Settings.wayRound * distance
    }
}
