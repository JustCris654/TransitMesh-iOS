import Domain
import Foundation

// How the rides stand, and what takes the place of one that cannot be taken. The times and the states are those of
// `Journey.updated(with:)`. What the guide adds is what only it knows: where the traveller is, and how late their vehicle.

extension Guide {
    mutating func take(_ news: JourneyNews?) {
        let before = self
        if let news { renewRides(with: news) }
        // A feed that is down does not fail the call: with no ride known, nothing is new.
        guard let news, news.rides.values.contains(where: { $0 != .unanswered }) else { return }
        newsAt = now
        noteMoves(since: before)
        checkChange()
    }

    private mutating func renewRides(with news: JourneyNews) {
        let refused = journey.rides.filter { journey.legs[$0].ride?.refusal != nil }
        journey = journey.updated(with: news)
        if news.hasAlternatives { forgetUnconfirmedAlternatives(after: news) }
        for index in journey.rides { renewTimes(of: index) }
        seeVehicle()
        for index in refused where journey.legs[index].ride?.refusal == nil { restore(index) }
        if news.hasAlternatives { restoreEarlier() }
    }

    /// The backend returns no alternative departures for a ride when it does not know the one before, and the journey keeps
    /// those of the plan. When the whole line is suspended, each of them would be announced as the next one, and then as
    /// canceled. A new search finds those that run.
    private mutating func forgetUnconfirmedAlternatives(after news: JourneyNews) {
        for index in journey.rides where isCanceled(index) {
            guard case .ride(var ride) = journey.legs[index].kind, ride.id != news.rideUnderWay,
                case .ride(let answer) = news.rides[ride.id], answer.alternatives.isEmpty
            else { continue }
            ride.alternatives = []
            journey.legs[index].kind = .ride(ride)
        }
    }

    /// The one that the traveller waits for, on its line. Only the whole line tells whether it is before their stop.
    private mutating func seeVehicle() {
        guard !isAboard, let index = rideIndex, tracks[index].isWhole, let seen = journey.legs[index].ride?.vehicle,
            seconds(since: seen.measuredAt) <= Settings.maxVehicleAge
        else { return }
        vehicle = ApproachingVehicle(seen, on: tracks[index])
    }

    /// The delay is measured again against the new times. Without a position, the part of it that they have already is not
    /// counted twice.
    mutating func renewTimes(of index: Int) {
        let before = tracks[index].stops[tracks[index].alight].arrival.instant
        tracks[index].takeTimes(of: journey.legs[index])
        guard index == leg, let along = progress.along else { return }
        if isOnLine {
            progress.lag = track.lag(at: along, now: progress.measuredAt)
            return
        }
        let later = tracks[index].stops[tracks[index].alight].arrival.instant.timeIntervalSince(before)
        let known = min(abs(later), abs(progress.lag))
        if later * progress.lag > 0 { progress.lag -= later > 0 ? known : -known }
    }

    /// The whole line of a ride. The progress on it stays where it was: the journey knows the line from the traveller's stop,
    /// the trip from its first one.
    mutating func take(_ trip: Trip) {
        for index in journey.rides where journey.legs[index].ride?.run == trip.run {
            let ride = journey.legs[index].withStops(of: trip)
            guard let track = LegTrack(ride, on: trip) else {
                otherVersions.insert(trip.run)
                continue
            }
            let shift = track.boardAlong - tracks[index].boardAlong
            (journey.legs[index], tracks[index]) = (ride, track)
            guard index == leg, let along = progress.along else { continue }
            progress.along = along + shift
            progress.furthest += shift
            progress.entry?.along += shift
        }
        seeVehicle()
    }

    // MARK: Another departure

    /// The next departure of the same line takes the place of a ride, when it is in time for the rest of the journey. A
    /// better way is looked for and proposed.
    mutating func replaceRide(_ index: Int, _ reason: Message.GivingUp) {
        if loss != nil { return }
        guard takeNext(index, reason, ready: earliestAtStop) else { return lose(.missed) }
        (vehicle, toldDeparture) = (nil, departure(of: index))
        searchOtherWays()
    }

    /// When the traveller can be at the stop of the ride to come, in a hurry.
    var earliestAtStop: Date { phase == .wait ? now : now + walkLeft / Settings.hurrySpeed }

    /// The same line from the same stop, for who is there at `ready`. `nil` when it does not leave again in time.
    ///
    /// Not `Journey.alternatives(forRideAt:at:)`: that one does not know where the traveller is, and drops all of them when
    /// the ride before has another arrival than the one that they were asked for.
    func nextDeparture(after index: Int, ready: Date, keepsConnections: Bool = true) -> Ride.Alternative? {
        let leg = journey.legs[index]
        guard let ride = leg.ride else { return nil }
        let earliest = max(ready, leg.departure.best.instant)
        return ride.alternatives.first {
            $0.state != .canceled && $0.from.kind == leg.from.kind && $0.line.label == ride.line.label
                && $0.departure.best.instant > earliest && $0.departure.best.instant <= earliest + Settings.longestWait
                && (!keepsConnections || journey.keepsConnections($0, forRideAt: index))
        }
    }

    /// `false` when there is no next departure.
    private mutating func takeNext(_ index: Int, _ reason: Message.GivingUp, ready: Date) -> Bool {
        let next = nextDeparture(after: index, ready: ready)
        // Once for a ride, also when it was taken back for a moment.
        say(.givenUp(named(index), reason, next: next?.departure.best), once: .givenUp(rideKey(index)))
        guard let next else { return false }
        take(next, insteadOfRideAt: index)
        return true
    }

    /// The first train that they can be in time for. Which one they take nobody sees, so it counts also when it is too late
    /// for the change after it: that is lost then, and told with the next news.
    mutating func takeNextUnderground(_ index: Int, ready: Date) {
        guard let next = nextDeparture(after: index, ready: ready, keepsConnections: false) else { return }
        say(.givenUp(named(index), .missed, next: next.departure.best), once: .givenUp(rideKey(index)))
        take(next, insteadOfRideAt: index)
        loss = nil
        if index == rideIndex { toldDeparture = departure(of: index) }
    }

    private mutating func take(_ next: Ride.Alternative, insteadOfRideAt index: Int) {
        let leg = journey.legs[index]
        if !isCanceled(index) {
            givenUp = GivenUpRide(leg: leg, track: tracks[index], wasSeen: hasVehiclePassed(index))
        }
        journey.legs[index] = leg.taking(next)
        tracks[index] = LegTrack(journey.legs[index])
        if change?.ride == index { change = nil }
        movedOnce[index] = nil
        if index == self.leg {
            // What was measured on the line of the other trip says nothing on this one.
            let waitingAt = progress.waitingAt
            progress = Progress()
            progress.waitingAt = waitingAt
        }
    }

    // MARK: A ride that can be taken after all

    /// Its feed says that a canceled ride runs, or that its vehicle calls at the stop again. Or the times leave enough for one
    /// that was lost.
    mutating func restore(_ index: Int) {
        let isNext = index == rideIndex && !isAboard
        guard isNext || index > leg, said.contains(.givenUp(rideKey(index))) else { return }
        let isInTime =
            isNext
            ? !hasVehiclePassed(index) && earliestAtStop <= departure(of: index) + Settings.missedGrace
            : goesOn(after: index - 1) || spare(before: index) >= leastSpare
        // It can run, but not for them.
        if isInTime { takeBackLoss(of: index) } else { explainAlert(about: index, with: index, isNext ? .missed : .changeLost) }
    }

    /// Without a sound: they have heard already that the journey does not go on, only the reason is another one. The alert
    /// can also be about another run that was in the place of the ride.
    private mutating func explainAlert(about index: Int, with other: Int, _ reason: Message.GivingUp) {
        guard case .givenUp(let key) = standing?.topic, key.leg == index else { return }
        standing = StandingAlert(message: .givenUp(named(other), reason, next: nil), topic: .givenUp(rideKey(other)))
    }

    /// One that gave way to the next departure is not asked for any more. At the stop it comes back among the other
    /// departures. Only a live one: a server that has just started knows of no cancellation.
    private mutating func restoreEarlier() {
        guard phase == .wait, loss == nil || loss == .missed, givenUp?.wasSeen != true, let ride = currentLeg.ride else { return }
        let earlier = ride.alternatives.first {
            $0.state == .live && journey.keepsConnections($0, forRideAt: leg) && $0.departure.best < currentLeg.departure.best
                && $0.departure.best.instant >= now && said.contains(.givenUp(Said.RideKey(leg: leg, run: $0.run)))
        }
        guard let earlier else { return }
        take(earlier, insteadOfRideAt: leg)
        (givenUp, vehicle, toldDeparture) = (nil, nil, departure(of: leg))
        takeBackLoss(of: leg)
    }

    /// The ride can be taken. What was said of it before is said again when it is time, also that it is canceled. That the
    /// journey goes on is only said when no other ride is lost.
    private mutating func takeBackLoss(of index: Int) {
        // As sure as what is taken back: the same answer says both.
        change = rideIndex.flatMap(changeProblem)
        if change?.isLoss == true { change?.isSure = true }
        if isChangeLost, let change { explainAlert(about: index, with: change.ride, refusal(of: change.ride) ?? .changeLost) }
        if lostChange == rideKey(index) { lostChange = nil }
        said.subtract([
            .givenUp(rideKey(index)), .restored(rideKey(index)), .leaveNow(timeKey(index)), .arriving(timeKey(index)),
        ])
        // The ride before it is still missed, or they are on another vehicle.
        guard loss == nil || (loss == .missed && index == rideIndex && !isAboard) else { return }
        let isRestLost = isRestLost
        endLoss()
        if !isRestLost { say(.restored(named(index)), once: .restored(rideKey(index))) }
    }

    // MARK: The next change

    /// Whether the rides after the next change can still be taken. The journey knows the times, the phone knows better how
    /// late the vehicle is that the traveller is on. Past the change, the way to the stop says whether the ride is missed.
    private mutating func checkChange() {
        let found = rideIndex.flatMap(changeProblem)
        // A loss is only as good as the times that told it.
        if let change, change.kind == .lost, change.isSure, said.contains(.givenUp(rideKey(change.ride))),
            found.map({ $0.kind == .tight || $0.ride > change.ride }) ?? true
        {
            return restore(change.ride)
        }
        guard var problem = found else {
            change = nil
            return
        }
        if let change, (change.ride, change.kind) == (problem.ride, problem.kind) {
            problem = change
            problem.isSure = change.isSure || isSaidAgain(change)
        } else {
            // The rest is as lost as it was, also for another reason: one that runs again can be too early for them.
            problem.isSure = isChangeLost && problem.isLoss
        }
        change = problem
        tellChange()
    }

    /// Another answer that leaves a ride where it is confirms where the one before it has put it. One that has nothing new of
    /// the ride does not, and one that comes at once has the same data.
    private mutating func noteMoves(since before: Guide) {
        for index in journey.rides {
            let (leg, old) = (journey.legs[index], before.journey.legs[index])
            guard let ride = leg.ride, let last = old.ride, ride.id == last.id, ride.knownAt != last.knownAt else { continue }
            var move = movedOnce[index] ?? RideMove(at: now)
            if ride.knownAt >= move.at + Settings.sameAnswer { move = RideMove(at: now) }
            move.departure += leg.departure.best.instant.timeIntervalSince(old.departure.best.instant)
            move.arrival += leg.arrival.best.instant.timeIntervalSince(old.arrival.best.instant)
            movedOnce[index] = move.departure == 0 && move.arrival == 0 ? nil : move
        }
    }

    /// One answer can be wrong. That a ride or a stop is canceled, only the news of that ride say. Too little time for a change
    /// comes from the two rides around it: there must be too little also without what only one answer has said of them. How
    /// late the vehicle under way is, the position says too.
    private func isSaidAgain(_ problem: ChangeProblem) -> Bool {
        let other = problem.saidAt + Settings.sameAnswer
        guard now >= other else { return false }
        guard problem.isAboutTime else { return journey.legs[problem.ride].ride.map { $0.knownAt >= other } ?? false }
        let before = ride(before: problem.ride)
        let (move, moveBefore) = (movedOnce[problem.ride], before.flatMap { movedOnce[$0] })
        if move == nil, moveBefore == nil { return true }
        var once = -(move?.departure ?? 0)
        if let before, let moveBefore, !isMeasured(before) || progress.measuredAt <= moveBefore.at { once += moveBefore.arrival }
        let spare = spare(before: problem.ride)
        // With more than `Settings.tight` the backend has called it tight. Its predictions move with each answer, so the limit
        // is the one of its verdict.
        let limit = problem.kind == .lost ? leastSpare : spare < Settings.tight ? Settings.tight : Settings.tightRare
        return spare + once < limit
    }

    /// Once it is sure. Behind a `loss` it waits.
    mutating func tellChange() {
        guard let problem = change, problem.isSure, loss == nil else { return }
        if problem.kind == .exitSkipped { return replaceExit() }
        let index = problem.ride
        if problem.kind == .tight {
            if isAlmostThere, let time = changeTime(before: index) { say(.changeRisk(time), once: .changeRisk(rideKey(index))) }
            return
        }
        if said.contains(.givenUp(rideKey(index))) {
            if search == nil, proposals == nil { searchJourney(before: nil) }
            return
        }
        if !takeNext(index, refusal(of: index) ?? .changeLost, ready: readyAt(index)) { lostChange = rideKey(index) }
        searchOtherWays()
    }

    /// The vehicle under way does not call at the stop to get off at any more: a train that ends before it, or a road that is
    /// closed. The last stop before it takes its place, else the first one after it. From there another way is needed.
    private mutating func replaceExit() {
        let (track, skipped, stops) = (track, currentLeg.to, stopsToCome)
        let stop = stops.last { $0 < track.alight } ?? stops.first { $0 > track.alight }
        say(.exitSkipped(skipped, instead: stop.map { track.stops[$0].name }))
        guard let stop else { return lose(.missed) }
        walkOn(from: track.stops[stop].coordinate)
        journey.legs[leg] = currentLeg.cut(at: stop, of: track)
        tracks[leg].alight = stop
        (skippedExit, change) = (skipped, nil)
        if phase == .off { enter(.ride) }
        searchJourney(before: nil)
    }

    private func changeProblem(after current: Int) -> ChangeProblem? {
        if isAboard, currentLeg.ride?.skipsEnd == true, !goesOn(after: leg) {
            return ChangeProblem(ride: leg, kind: .exitSkipped, saidAt: now)
        }
        // What follows is open until another way is chosen.
        if skippedExit != nil { return nil }
        var tight: ChangeProblem?
        for index in journey.rides where index > current {
            if isCanceled(index) { return ChangeProblem(ride: index, kind: .canceled, saidAt: now) }
            if goesOn(after: index - 1) { continue }
            let spare = spare(before: index)
            // What was told stays until the times leave enough for the ride again. On board the arrival wavers with each
            // position, so there it takes as much as it took to lose the ride.
            let wasLost = change.map { $0.ride == index && $0.kind == .lost && $0.isSure } ?? false
            if spare < (wasLost ? isAboard ? Settings.lostFar : 0 : leastSpare) {
                return ChangeProblem(ride: index, kind: .lost, saidAt: now)
            }
            // Of a ride that seldom leaves, the backend calls tight also a little more.
            let isTight = journey.changes.first { $0.ride == index }?.verdict == .tight
            if spare < Settings.tight || isTight { tight = tight ?? ChangeProblem(ride: index, kind: .tight, saidAt: now) }
        }
        // It does not hide a later one that is lost.
        return tight
    }

    /// Soon at the change: the times are good now, and there is still something to do.
    private var isAlmostThere: Bool { isAboard && seconds(until: arrival(of: leg)) <= Settings.changeSoon }

    /// Seconds at the stop of a ride after a change, and with how many it is not lost yet.
    private func spare(before index: Int) -> TimeInterval { departure(of: index).timeIntervalSince(readyAt(index)) }
    private var leastSpare: TimeInterval { isAlmostThere ? 0 : -Settings.lostFar }

    /// When the traveller is at the stop of a ride after a change.
    private func readyAt(_ index: Int) -> Date {
        guard let before = ride(before: index) else { return now }
        return arrival(of: before) + walk(after: before)
    }
}

extension ApproachingVehicle {
    /// On its line, near where it is due. `nil` when it is somewhere else.
    fileprivate init?(_ vehicle: Vehicle, on track: LegTrack) {
        let time = vehicle.measuredAt
        let from = track.along(at: time - Settings.vehicleLate)
        let to = track.along(at: time + Settings.vehicleEarly) + Settings.follow
        let place = track.path.pass(of: vehicle.coordinate, from: from, to: to, around: track.along(at: time))
        guard let first = track.path.passes(of: vehicle.coordinate, from: from, to: to).first,
            !track.isExact || place.beside <= Settings.vehicleBeside
        else { return nil }
        self.init(coordinate: vehicle.coordinate, measuredAt: time, along: place.along, least: first.along)
    }
}

extension Leg {
    /// The leg with another departure in its place, until its own trip is known: the same stops, later.
    fileprivate func taking(_ next: Ride.Alternative) -> Leg {
        guard let old = ride else { return self }
        let later = next.departure.best.instant.timeIntervalSince(departure.best.instant)
        var passes = old.passes
        for index in passes.indices {
            passes[index].arrival.instant += later
            passes[index].departure.instant += later
        }
        let ride = Ride(
            run: next.run, line: next.line, headsign: next.headsign, trainNumber: next.trainNumber, state: next.state,
            knownAt: next.knownAt, board: next.board, alight: next.alight, passes: passes, alerts: [], isTightChange: false,
            alternatives: old.alternatives.filter { $0.departure.best > next.departure.best })
        return Leg(
            kind: .ride(ride), from: next.from, to: next.to, departure: next.departure, arrival: next.arrival,
            distance: distance, path: path)
    }

    /// With the stops between the two ends, when they are others than those known, and with where the vehicle goes: trains
    /// have no headsign, and their boards show where they end.
    fileprivate func withStops(of trip: Trip) -> Leg {
        guard var ride, 0 <= ride.board, ride.board < ride.alight, ride.alight < trip.calls.count else { return self }
        let calls = trip.calls[(ride.board + 1)..<ride.alight]
        if ride.passes.map(\.stop.id) != calls.map(\.stop.id) {
            ride.passes = calls.map {
                Ride.Pass(
                    stop: $0.stop, arrival: $0.arrival.best, departure: $0.departure.best, isSkipped: $0.state == .canceled)
            }
        }
        ride.headsign = ride.headsign ?? trip.headsign ?? trip.calls.last?.stop.name
        var leg = self
        leg.kind = .ride(ride)
        return leg
    }
}
