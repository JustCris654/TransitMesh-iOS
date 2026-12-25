import Domain
import Foundation

// Finding the traveller from nothing: only the journey, one position and the time. And their own corrections.

extension Guide {
    mutating func place(since start: Date) {
        if !hasSignal, seconds(since: start) < Settings.placeWithoutPosition { return }
        let likely = likelyOnes
        let best = likely.map(\.score).min() ?? 0
        // The earlier one leads to the later by itself. Only that they got off shows late: a ride must be about as likely as
        // what follows it.
        let chosen = likely.firstIndex { $0.placement.phase != .ride || $0.score - best < Settings.placeSame }
        guard let chosen else { return }
        // Phases that follow each other sort themselves out. Whether they got off a ride only the traveller knows.
        let isClear = chosen == 0 && likely.enumerated().allSatisfy { $1.order == likely[0].order + $0 }
        let before = self
        let placement = likely[chosen].placement
        settle(placement, waitingAt: nil)
        if !hasSignal {
            guess = guess ?? Guess(before)
            begin(asSince: before)
        }
        // Still where the journey starts: there is nothing to ask.
        if placement.phase == .ready, isClear { return }
        question = Question(askedAt: now, options: likely.map(\.placement), isClear: isClear)
    }

    /// Back to where the traveller was before the clock alone placed them.
    mutating func takeBack(_ guess: Guess) {
        enter(guess.phase, leg: guess.leg)
        (progress, marks) = (guess.progress, guess.marks)
        self.guess = nil
    }

    /// Nobody corrected a likely guess, or the way since then has answered.
    func isAnswered(_ question: Question) -> Bool {
        if let along = progress.along, let entry = progress.entry, along - entry.along >= Settings.boarded { return true }
        return question.isClear && seconds(since: question.askedAt) > Settings.question
    }

    mutating func settle(_ placement: Placement, waitingAt: Coordinate?) {
        if placement.phase == .ride, isAboard, placement.leg == leg { return rideOn() }
        let before = self
        let isSameStop = placement.phase == .wait && (phase == .wait || phase == .board) && placement.leg == leg
        let isSameWalk = placement.phase == .walk && phase == .walk && placement.leg == leg
        let isStillOnFoot = (placement.phase == .ready || placement.phase == .walk) && placement.leg == leg
        enter(placement.phase, leg: placement.leg)
        // Until a position says something else, they have gone on along the same walk.
        (progress, placingSince) = (isSameWalk && !hasSignal ? before.progress : Progress(), nil)
        if isSameWalk { (progress.toldTurn, progress.bestMargin) = (before.progress.toldTurn, before.progress.bestMargin) }
        if placement.phase == .wait {
            // Who was there before the pause has not come only now: a train that left meanwhile can be theirs.
            (progress.waitingAt, atStopSince) = (
                waitingAt ?? currentLeg.from.coordinate, isSameStop ? before.atStopSince ?? now : now
            )
        }
        if placement.phase == .ride { getOnBoard(isTold: false) } else { startHere() }
        // Where they were, or on the way from home by now, a ride that is lost is still lost.
        if isSameStop || isStillOnFoot, before.loss == .missed {
            (loss, search, proposals, isWayNeeded) = (.missed, before.search, before.proposals, before.isWayNeeded)
        }
    }

    /// Still on the same vehicle: the ride goes on with its alert, with what was lost on it and what is offered. How far the
    /// vehicle was and how late tell two passes on the same road apart. Without a signal the delay is that of "Sono a bordo".
    private mutating func rideOn() {
        let marks = marks
        enter(phase)
        (self.marks, placingSince, progress.beside) = (marks, nil, nil)
        if let fix, hasSignal { follow(fix) }
        if loss == .early || (loss == .offRoute && isOnLine) { endLoss() }
    }

    /// Placed by the clock alone: nobody saw when this walk or this wait began. If it began now, they would come too late for
    /// a train that has left meanwhile. It is as old as before the pause, or as the arrival of the vehicle before it.
    private mutating func begin(asSince before: Guide) {
        if phase == .walk, before.phase == .walk, leg == before.leg {
            phaseSince = before.phaseSince
        } else if phase == .walk || phase == .wait, let ride = ride(before: leg), ride >= before.leg {
            phaseSince = min(now, before.arrival(of: ride))
            if phase == .wait { atStopSince = min(now, phaseSince + walk(after: ride)) }
        }
    }

    /// Whether somebody who comes to light after a while without a position, as from the underground, seems to have a ride
    /// behind them that nobody saw to its end. Who is on it, also past their stop, is seen by the way that they go.
    var isPastRide: Bool {
        guard let ride = rideIndex, !isOnLinePastStop else { return false }
        let likely = likelyOnes.map(\.placement)
        let isAsBefore = likely.contains { $0.leg < ride || ($0.leg == ride && ($0.phase == .wait || isAboard)) }
        return !isAsBefore && likely.contains { $0.leg > ride }
    }

    /// On the line of the vehicle under way, beyond the stop to get off at.
    private var isOnLinePastStop: Bool {
        guard isAboard, track.isExact, let fix else { return false }
        let from = track.alightAlong + Settings.hereMax
        let found = track.path.nearest(to: fix.coordinate, from: from, to: track.alightAlong + Settings.passedReach)
        return found.beside <= Settings.besideLine && found.along > from
    }

    private var likelyOnes: [Candidate] {
        let candidates = candidates
        let best = candidates.map(\.score).min() ?? 0
        return candidates.filter { $0.score - best < Settings.placeClear }
    }

    private struct Candidate {
        var placement: Placement
        var score: Double
        var order: Int
    }

    /// Every phase of every leg to come, in order. One point for each `placePoint` from its line and `placePointTime` from its
    /// time.
    private var candidates: [Candidate] {
        let position = hasSignal ? fix?.coordinate : nil
        var candidates: [Candidate] = []
        func add(_ phase: Phase, _ index: Int, distance: Double, from: Date = .distantPast, until: Date = .distantFuture) {
            let gap = max(0, seconds(until: from), seconds(since: until))
            candidates.append(
                Candidate(
                    placement: Placement(phase: phase, leg: index),
                    score: distance / Settings.placePoint + gap / Settings.placePointTime, order: candidates.count))
        }
        func distance(to other: Coordinate) -> Double { position.map { $0.distance(to: other) } ?? 0 }
        if phase == .ready, let first = rideIndex {
            add(.ready, 0, distance: distance(to: currentLeg.from.coordinate), until: leaveAt(for: first))
        }
        for index in leg..<journey.legs.count {
            let (candidate, track) = (journey.legs[index], tracks[index])
            let start = ride(before: index).map { arrival(of: $0) } ?? .distantPast
            guard candidate.ride != nil else {
                // The way of a walk can still be unknown.
                let beside = track.path.points.isEmpty ? 0 : position.map { track.path.nearest(to: $0).beside } ?? 0
                add(
                    .walk, index, distance: beside, from: start,
                    until: ride(after: index).map { departure(of: $0) } ?? .distantFuture)
                continue
            }
            if index > leg || !isAboard, !goesOn(after: index - 1) {
                add(.wait, index, distance: distance(to: candidate.from.coordinate), from: start, until: departure(of: index))
            }
            guard let position else {
                add(.ride, index, distance: 0, from: departure(of: index), until: arrival(of: index))
                continue
            }
            let found = track.path.pass(
                of: position, from: track.boardAlong, to: track.alightAlong, around: track.along(at: now))
            // How late the vehicle under way is was measured before the pause.
            let due = track.time(at: found.along) + (isAboard && index == leg ? progress.lag : 0)
            add(.ride, index, distance: wayOff(track, from: position, beside: found.beside), from: due, until: due)
        }
        return candidates
    }

    /// From the line of a ride. One that is drawn straight from stop to stop says less, but who is far from all of them is
    /// not on it: else the train to come takes who still waits for the bus to its station.
    private func wayOff(_ track: LegTrack, from position: Coordinate, beside: Double) -> Double {
        if track.isExact { return beside }
        let toStop = track.stops[track.board...track.alight].map { $0.coordinate.distance(to: position) }.min() ?? 0
        return max(0, beside - Settings.sketchBeside * toStop)
    }

    // MARK: The traveller corrects the guide

    /// Of who says that they are off, what was measured before says nothing against it: until then they were on a vehicle.
    mutating func startOnFoot() {
        trail = trail.suffix(1)
        marks.insert(.saidOff)
    }

    /// "Sono sceso" has no effect once the guide has seen it: the walk that follows would be left out. That they are at the
    /// stop is taken also on board: who is moving after all is seen on the vehicle again within seconds.
    mutating func correct(_ tap: Tap) {
        question = nil
        if tap == .confirm || phase == .done { return }
        placingSince = nil
        switch tap {
        case .confirm: break
        case .search: searchJourney(before: nil)
        case .gotOff:
            guard isAboard || phase == .board || loss == .offRoute else { return }
            correctGotOff()
            startOnFoot()
        case .atStop:
            guard let index = rideIndex else { return }
            let isForNext = isAboardUnknown && canWaitForNext(index)
            arriveAtStop(index, at: placeNow ?? journey.legs[index].from.coordinate)
            if isForNext { replaceRide(index, .overdue) }
        case .boarded:
            // On the last walk, they are still on the ride before it.
            guard let index = phase == .ready ? likeliestRide : rideIndex ?? ride(before: leg) else { return }
            // When they were last known to wait.
            let waited =
                phase == .wait || phase == .board ? max(atStopSince ?? .distantPast, fix?.at ?? .distantPast) : .distantPast
            if index != leg { enter(.board, leg: index) }
            takeLateOne()
            if !isAboard {
                // The vehicle has left since then: at its own time, if that is between the two. An alert to get off that comes
                // early is better than a late one.
                let departure = departure(of: index)
                progress.lag = min(now, max(waited, departure)).timeIntervalSince(departure)
            }
            progress.along = nil
            getOnBoard()
        }
    }

    private mutating func correctGotOff() {
        if loss?.isPassed == true { return getOffElsewhere() }
        let toExit = placeNow?.distance(to: currentLeg.to.coordinate)
        if !isAboard, loss == .offRoute, toExit ?? .infinity > Settings.leftEarlyStop { return goBackToStop() }
        let isBefore = phase == .ride || (phase == .off && !marks.contains(.reachedExit))
        guard isBefore, toExit ?? 0 > Settings.leftEarlyStop else { return getOff() }
        // Tapped by mistake on the alert, the ride goes on once the vehicle does.
        enter(.ride)
        lose(.early)
        searchJourney(before: nil)
    }

    /// Never seen on board of the ride: it was another vehicle, and theirs leaves from its stop, now or later.
    private mutating func goBackToStop() {
        enter(.walk)
        progress = Progress()
        endLoss()
        if walkLeft > Settings.startMax { lose(.missed) }
    }

    /// Of the rides to come, the one that fits best with where the traveller is.
    private var likeliestRide: Int? {
        candidates.filter { $0.placement.phase == .ride }.min { $0.score < $1.score }?.placement.leg
    }
}
