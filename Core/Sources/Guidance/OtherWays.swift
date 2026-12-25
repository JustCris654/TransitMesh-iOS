import Domain
import Foundation

// Without the ride of the plan: what is looked for, and what the traveller chooses.

extension Guide {
    /// The journey cannot go on as planned. Where the traveller can do nothing else, a new one is looked for at once.
    mutating func lose(_ loss: Loss) {
        forgetOtherWays()
        self.loss = loss
        if loss == .missed || loss.isPassed { searchJourney(before: nil) }
    }

    /// The `loss` is over. A later ride can be lost all the same: then what is offered stays.
    mutating func endLoss() {
        guard isRestLost else { return forgetOtherWays() }
        loss = nil
        tellChange()
        if search == nil, proposals == nil { searchJourney(before: nil) }
    }

    /// As if nothing was lost.
    mutating func forgetOtherWays() { (loss, search, proposals, isWayNeeded) = (nil, nil, nil, false) }

    /// From the vehicle that the traveller is on, else from here and now. `deadline`: when a better way must arrive. `nil`:
    /// without another way the journey cannot go on.
    mutating func searchJourney(before deadline: Date?) {
        let isOnVehicle = isAboard && loss != .offRoute && loss != .early
        let next = isOnVehicle ? nextStop : nil
        var request = request
        request.window = nil
        request.time = .departure(now)
        // Only what the guidance can follow.
        (request.options.shared, request.options.own) = ([], nil)
        // Not any stop of the place where they started. That of the destination stays.
        request.originPlace = nil
        request.origin =
            if let next {
                track.stops[next].coordinate
            } else if isOnVehicle, !hasSignal {
                // By the clock, at the end of its line.
                currentLeg.to.coordinate
            } else {
                fixOfPhase?.coordinate ?? progress.waitingAt ?? currentLeg.from.coordinate
            }
        request.onBoard = nil
        if let next, let ride = currentLeg.ride {
            request.onBoard = JourneyRequest.OnBoard(run: ride.run, nextStop: track.isWhole ? next : ride.board + next)
        }
        search = Search(kind: .journey(before: deadline), request: request, madeAt: now)
        (proposals, isWayNeeded) = (nil, deadline == nil)
    }

    /// A better way than the rest of the journey. Any one, when that does not go on as planned.
    mutating func searchOtherWays() { searchJourney(before: isRestLost ? nil : journeyArrival - Settings.better) }

    /// On another part of the journey, where nobody is lost any more. Another way that was found, or looked for, began before
    /// it: it is looked for anew from here.
    mutating func startHere() {
        if let fix, hasSignal { follow(fix) }
        let isNeeded = isWayNeeded || isRestLost
        let isWanted = isRestLost || (loss == nil && (proposals != nil || search?.isForJourney == true))
        forgetOtherWays()
        if isWanted { searchJourney(before: isNeeded ? nil : journeyArrival - Settings.better) }
    }

    /// Off at another stop than that of the plan: on foot from there to where the walk after the ride goes. The way is asked
    /// for once they are on it.
    mutating func walkOn(from place: Coordinate) {
        let (ride, next) = (currentLeg, leg + 1)
        if next == journey.legs.count {
            // The stop was the destination.
            journey.legs.append(
                Leg(
                    kind: .walk([]), from: ride.to, to: ride.to, departure: ride.arrival, arrival: ride.arrival, distance: 0,
                    path: []))
            tracks.append(LegTrack(journey.legs[next]))
        }
        var walk = journey.legs[next]
        // Where the next ride leaves from the same stop, the guide leads back to it.
        guard walk.mode == .walk else { return }
        let metres = place.distance(to: walk.to.coordinate) * Settings.detour
        (walk.kind, walk.distance, walk.path) = (.walk([]), Int(metres.rounded()), [])
        walk.arrival.best.instant = walk.departure.best.instant + metres / request.options.pace.metresPerSecond
        (journey.legs[next], tracks[next]) = (walk, LegTrack(walk))
    }

    /// A search that nobody could answer for a while starts again from here and now: the first one offers vehicles that have
    /// left, or a walk from where the traveller was. And what was found is looked for again, because nobody asks how its
    /// rides stand.
    mutating func renewSearch() {
        guard let search else {
            let isOld = proposedAt.map { seconds(since: $0) >= Settings.proposalsOld } ?? false
            if isOld, proposals?.isEmpty == false, placingSince == nil { searchAgain() }
            return
        }
        if seconds(since: search.madeAt) < Settings.searchOld { return }
        switch search.kind {
        // Who is still off the path needs another one.
        case .walk: self.search = nil
        case .journey: if loss?.isPassed == true, proposals == nil { loseStop() } else { searchAgain() }
        }
    }

    /// What is offered stays until the answer is there.
    private mutating func searchAgain() {
        let offered = proposals
        searchJourney(before: isWayNeeded ? nil : journeyArrival - Settings.better)
        proposals = offered
    }

    mutating func take(_ journeys: [Journey], for request: JourneyRequest) {
        guard let search, search.request == request else { return }
        self.search = nil
        switch search.kind {
        case .journey(let deadline):
            let found = journeys.filter { other in
                guard let arrival = other.arrival?.instant, Self.canFollow(other), canBeTaken(other) else { return false }
                return deadline.map { arrival <= $0 } ?? true
            }
            proposals = found.isEmpty && deadline != nil ? nil : Array(found.prefix(Settings.maxProposals))
            proposedAt = now
        case .walk:
            // The present time counts also for no answer worth a walk: the next try comes later.
            reroutes = reroutes.filter { seconds(since: $0) <= Settings.quietWithin } + [now]
            if let walk = journeys.first?.legs.first, walk.mode == .walk, currentLeg.mode == .walk { reroute(along: walk) }
        }
    }

    private mutating func reroute(along walk: Leg) {
        var walk = walk
        walk.to = currentLeg.to
        (journey.legs[leg], tracks[leg]) = (walk, LegTrack(walk))
        // The stop is the same, and with it the time that there was.
        let bestMargin = progress.bestMargin
        progress = Progress()
        (progress.isBehind, progress.bestMargin) = (beginsBehind, bestMargin)
        if let fix { follow(fix) }
        if !isQuiet { say(.rerouted(isBehind: progress.isBehind)) }
    }

    /// Whether the first metres of the walk go back where the traveller comes from.
    private var beginsBehind: Bool {
        guard isWalking, let stretch = stretch(Settings.footWindow), let start = track.path.points.first,
            let ahead = track.path.point(at: Settings.turnBack)
        else { return false }
        let degrees = abs(stretch.first.coordinate.course(to: stretch.last.coordinate) - start.course(to: ahead))
        return min(degrees, 360 - degrees) > Settings.turnBackDegrees
    }

    /// What was found is over once its first vehicle cannot be caught any more, or the one under way is at its stop. Where
    /// they get off anyway, it stays. And one that is only better must be.
    mutating func dropGone() {
        guard let proposals else { return }
        let latest = isWayNeeded ? .distantFuture : journeyArrival - Settings.stillBetter
        let left = proposals.filter { other in
            // Who sets out on foot later arrives later.
            let arrival = (other.moved(to: now) ?? other).arrival
            return canBeTaken(other) && arrival.map { $0.instant <= latest } ?? false
        }
        if left.count == proposals.count { return }
        self.proposals = left.isEmpty ? nil : left
        if left.isEmpty, isWayNeeded { searchJourney(before: nil) }
    }

    private func canBeTaken(_ other: Journey) -> Bool {
        guard let first = other.rides.first, let ride = other.legs[first].ride else { return true }
        guard beginsAboard(other) else {
            let start = other.legs[first].from.coordinate
            // The way of the plan, but for what they have gone of it: a straight line can go through houses and over water.
            let planned = Double(other.legs[..<first].map(\.distance).reduce(0, +))
            let walk = placeNow.map { here in
                max(here.distance(to: start) * Settings.detour, planned - here.distance(to: other.legs[0].from.coordinate))
            }
            return other.legs[first].departure.best.instant >= now && !isTooFar(from: other.legs[first], walk: walk ?? 0)
        }
        let track = track
        if let own = currentLeg.ride, ride.run == own.run {
            let stop = track.isWhole ? ride.alight : ride.alight - own.board
            if track.stops.indices.contains(stop) {
                let along = track.stops[stop].along
                // Who has passed their stop is told to get off there.
                if case .passed(let next) = loss, next?.along == along { return true }
                return stop == track.alight || along > rideAlong + Settings.button
            }
        }
        // On the other trip of a train there is only the time.
        return other.legs[first].arrival.best.instant > now
    }

    // MARK: The choice of the traveller

    /// One of the proposals takes the place of the whole journey. While the traveller reads its question a new answer can
    /// come, with other times: it is still the same one.
    mutating func choose(_ other: Journey) {
        guard let other = proposals?.first(where: { $0.id == other.id }) else { return }
        let before = self
        let staysAboard = beginsAboard(other)
        self = Guide(following: staysAboard ? joined(to: other) : other, from: request, at: now)
        (trail, reroutes, origin) = (before.trail, before.reroutes, before.fixOfPhase?.coordinate)
        if staysAboard {
            stayOnBoard(from: before)
        } else if before.isAboard || before.phase == .board {
            // Who is still on a vehicle, or has just left one, is on the way to the new stop already.
            enter(.walk)
        }
    }

    /// The journey that was found, from the ride under way. The backend has the traveller leave where the vehicle is, now:
    /// the ride keeps the time when it left its stop, which tells how late it is.
    private func joined(to other: Journey) -> Journey {
        var journey = other
        guard let own = currentLeg.ride, let next = other.legs[0].ride else { return other }
        if next.run == own.run {
            let stop = track.isWhole ? next.board : next.board - own.board
            if track.stops.indices.contains(stop) { journey.legs[0].departure.best = track.stops[stop].departure }
            return journey
        }
        // The other trip that a train goes on as can start farther ahead: until there the ride under way goes on.
        let start = other.legs[0].from.coordinate
        let joint = track.stops.indices.first {
            $0 > track.board && track.stops[$0].along > rideAlong
                && track.stops[$0].coordinate.distance(to: start) <= Settings.sameStation
        }
        guard let joint else { return other }
        journey.legs[0].departure.best.instant = track.stops[joint].departure.instant
        journey.legs[0].departure.scheduled = nil
        journey.legs.insert(currentLeg.cut(at: joint, of: track), at: 0)
        return journey
    }

    /// The new journey begins on the vehicle that the traveller is on: on the same trip its line and the way done so far
    /// stay, only the stop to get off at can be another.
    private mutating func stayOnBoard(from before: Guide) {
        enter(.ride)
        (placingSince, progress.lag) = (nil, before.progress.lag)
        // They have heard of the stop. The rest was about other rides, or about these in another place.
        said = before.said.filter { $0.exit != nil }
        guard let ride = currentLeg.ride, ride.run == before.currentLeg.ride?.run, before.track.isWhole,
            0 <= ride.board, ride.board < ride.alight, ride.alight < before.track.stops.count
        else { return }
        tracks[0] = before.track
        (tracks[0].board, tracks[0].alight) = (ride.board, ride.alight)
        let old = before.progress
        (progress.along, progress.measuredAt, progress.furthest) = (old.along, old.measuredAt, old.furthest)
        progress.beside = old.beside
        // The backend has the vehicle at no stop before now: the times that it gives have the delay already.
        renewTimes(of: 0)
    }
}

extension Leg {
    /// The ride as far as another stop of its line.
    func cut(at alight: Int, of track: LegTrack) -> Leg {
        guard var ride else { return self }
        let end = track.stops[alight]
        ride.alight = ride.board + alight - track.board
        ride.skipsEnd = end.isSkipped
        ride.passes = track.stops[(track.board + 1)..<alight].map {
            Ride.Pass(
                stop: Stop(id: $0.id, name: $0.name, coordinate: $0.coordinate), arrival: $0.arrival,
                departure: $0.departure, isSkipped: $0.isSkipped)
        }
        var leg = self
        leg.kind = .ride(ride)
        leg.to = LegEnd(kind: .stop(end.id), name: end.name, coordinate: end.coordinate)
        leg.arrival = RunTime(best: end.arrival)
        return leg
    }
}

extension Coordinate {
    /// Degrees clockwise from north, exact enough within a town.
    func course(to other: Coordinate) -> Double {
        let east = (other.longitude - longitude) * cos(latitude * .pi / 180)
        return (atan2(east, other.latitude - latitude) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
