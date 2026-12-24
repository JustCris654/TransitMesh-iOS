import Domain
import Foundation

// From a position to the progress on the leg, and to the speed.

extension Guide {
    mutating func keep(_ position: Position) {
        // One from the future would hold back all that follow. A negative accuracy is that of no position.
        guard abs(seconds(since: position.measuredAt)) <= Settings.maxPositionAge, position.accuracy >= 0,
            position.coordinate.latitude.isFinite, position.coordinate.longitude.isFinite
        else { return }
        guard position.accuracy <= Settings.maxAccuracy else {
            coarseAt = position.measuredAt
            return
        }
        let fix = Fix(coordinate: position.coordinate, accuracy: position.accuracy, at: position.measuredAt)
        if let last = trail.last, last.at >= fix.at { return }
        let silence = fix.at.timeIntervalSince(trail.last?.at ?? phaseSince)
        let limit = phase == .walk || phase == .ready ? Settings.maxFootSpeed : Settings.maxVehicleSpeed
        if let last = trail.last, last.speedNeeded(to: fix) > limit {
            let agrees = doubtful.last.map { $0.speedNeeded(to: fix) <= Settings.maxVehicleSpeed } ?? false
            doubtful = agrees ? doubtful + [fix] : [fix]
            if doubtful.count < Settings.agreeingPositions { return }
            // What came before the jump says nothing about the speed.
            trail = doubtful
        } else if let last = trail.last, fix.at.timeIntervalSince(last.at) > Settings.gap {
            trail = [fix]
        } else {
            trail.removeAll { fix.at.timeIntervalSince($0.at) > Settings.trail }
            trail.append(fix)
        }
        doubtful = []
        origin = origin ?? fix.coordinate
        fastCount = isFast() ? fastCount + 1 : 0
        // In the underground the app goes on without a position, and nobody saw the ride: as after a pause.
        if silence > Settings.gap, isPastRide { placingSince = now }
        // Until the traveller is found, a position says nothing of the leg that they were on.
        if placingSince == nil { follow(fix) }
    }

    /// Progress on the current leg. Only near the last known point, so that loops stay in order.
    mutating func follow(_ fix: Fix) {
        let isRide = currentLeg.ride != nil
        // Back to the stop on foot: there is no path.
        if phase == .done || (isRide && phase == .walk) { return }
        let found = place(of: fix, isRide: isRide)
        progress.beside = found.beside.isFinite ? found.beside : nil
        if isOffLine {
            if isRide, let place = placeElsewhere { startAgain(at: place) }
            return
        }
        setProgress(found, fix)
    }

    private mutating func setProgress(_ place: Projection, _ fix: Fix) {
        (progress.along, progress.measuredAt) = (place.along, fix.at)
        if !trail.isEmpty { trail[trail.count - 1].along = place.along }
        progress.furthest = max(progress.furthest, place.along)
        progress.entry = progress.entry ?? Progress.Entry(at: fix.at, along: place.along)
        if currentLeg.ride != nil { progress.lag = track.lag(at: place.along, now: fix.at) }
    }

    /// Not near the last known place, but on the line, where some positions in a row go along it: one bad position can put
    /// the vehicle a kilometre away from where it is. `nil` for one of the other direction, that goes back.
    private var placeElsewhere: Projection? {
        let last = trail.suffix(Settings.offPositions)
        guard track.isExact, last.count == Settings.offPositions, last.allSatisfy({ $0.at > progress.measuredAt }) else {
            return nil
        }
        let places = last.map {
            track.path.pass(
                of: $0.coordinate, from: track.boardAlong - Settings.follow, to: track.alightAlong + Settings.follow,
                around: track.along(at: $0.at))
        }
        let isAlong = zip(places, places.dropFirst()).allSatisfy { $0.along <= $1.along + Settings.wobble }
        return isAlong && places.allSatisfy { $0.beside <= Settings.besideLine } ? places.last : nil
    }

    /// What was said of the stop to get off at came from the wrong place too, and is said again when it is time.
    private mutating func startAgain(at place: Projection) {
        guard let fix else { return }
        if isAboard {
            if loss?.isPassed == true { forgetOtherWays() }
            if phase == .off { enter(.ride) }
            said.subtract([
                .nextOff(stopKey, isSure: true), .nextOff(stopKey, isSure: false), .lastStop(stopKey, isSure: true),
                .lastStop(stopKey, isSure: false), .offHere(stopKey),
            ])
        }
        (progress.furthest, progress.beside, progress.entry) = (place.along, place.beside, nil)
        setProgress(place, fix)
    }

    /// Nobody turns back on the way, unless there is nothing ahead.
    private func place(of fix: Fix, isRide: Bool) -> Projection {
        if !isRide, let found = placeWithinReach(of: fix) { return found }
        let path = track.path
        guard let (from, to, around) = window(at: fix.at, isRide: isRide) else { return path.nearest(to: fix.coordinate) }
        let after = progress.furthest - Settings.wobble
        let ahead = path.pass(
            of: fix.coordinate, from: max(from, progress.furthest - Settings.followBack), to: to, around: around, after: after)
        if ahead.beside <= besideLimit { return ahead }
        return path.pass(of: fix.coordinate, from: from, to: to, around: around, after: after)
    }

    /// Where somebody on foot can have got to: a path often comes back close beside itself. Counted from the furthest point,
    /// because positions go back and forth. `nil` when they are not there.
    private func placeWithinReach(of fix: Fix) -> Projection? {
        let to =
            progress.along == nil
            ? Settings.reachFirst
            : progress.furthest + Settings.maxFootSpeed * fix.at.timeIntervalSince(progress.measuredAt) + Settings.reach
        let found = track.path.nearest(
            to: fix.coordinate, from: max(0, progress.furthest - Settings.reachBack), to: to,
            after: progress.furthest - Settings.wobble)
        let isBeyond = progress.along == nil && found.along >= to
        return !isBeyond && found.beside <= max(Settings.reachBeside, fix.accuracy) ? found : nil
    }

    /// Where on the line of the current leg to look for the traveller, and where they should be: a line can use a road twice.
    /// `nil`: anywhere on a walk.
    private func window(at time: Date, isRide: Bool) -> (from: Double, to: Double, around: Double)? {
        if let along = progress.along {
            let due = isRide ? track.along(at: time - progress.lag) : 0
            let speed = isRide ? Settings.maxVehicleSpeed : Settings.maxFootSpeed
            let reach = Settings.follow + speed * time.timeIntervalSince(progress.measuredAt)
            return (along - Settings.follow, along + reach, max(due, progress.furthest + Settings.ahead))
        }
        guard isRide else { return nil }
        let board = track.boardAlong
        if phase != .board, !isAboard { return (board - Settings.follow, board + Settings.follow, board) }
        // The first position on the vehicle can come minutes after the departure.
        return (board - Settings.follow, track.alightAlong + Settings.follow, track.along(at: time))
    }

    // MARK: Speed

    /// The positions at the two ends of the last seconds. `nil` when there are too few.
    func stretch(_ time: TimeInterval) -> Stretch? {
        guard hasSignal, let last = trail.last else { return nil }
        let first = trail.last { last.at.timeIntervalSince($0.at) >= time } ?? trail[0]
        let stretch = Stretch(first: first, last: last)
        return stretch.time < time / 2 ? nil : stretch
    }

    /// Over the last seconds, straight from there to here. `nil` when the positions do not say.
    func speed(over time: TimeInterval) -> Double? { stretch(time).map { $0.way / $0.time } }

    /// The same, but only what the error of the two positions cannot explain: a walker with bad ones seems to run.
    func sureSpeed(over time: TimeInterval) -> Double? {
        stretch(time).map { max(0, $0.way - ($0.first.accuracy + $0.last.accuracy) / 2) / $0.time }
    }

    /// At the speed of the vehicle of a ride, whatever the error of the positions. For what is said loudly.
    func isSurelyRiding(_ index: Int) -> Bool {
        if isBoat(index) { return (sureSpeed(over: Settings.boardedBoatWindow) ?? 0) >= Settings.boardedBoatSpeed }
        return [Settings.speedWindow, Settings.longSpeedWindow]
            .contains { (sureSpeed(over: $0) ?? 0) >= Settings.vehicleSpeed }
    }

    func isFast(over time: TimeInterval = Settings.speedWindow) -> Bool {
        (speed(over: isBoat(leg) ? Settings.boatWindow : time) ?? 0) >= vehicleSpeed
    }

    var isStill: Bool { speed(over: Settings.speedWindow).map { $0 < Settings.stillSpeed } ?? false }

    var isWalking: Bool {
        guard let speed = speed(over: Settings.footWindow) else { return false }
        return speed >= Settings.minWalkSpeed && speed <= min(Settings.maxWalkSpeed, vehicleSpeed)
    }

    /// At the speed of a vehicle for some positions.
    var isOnTheMove: Bool { fastCount >= Settings.fastPositions }

    func isBoat(_ index: Int) -> Bool { journey.legs[index].mode == .ferry }

    /// From which speed on somebody is on the vehicle of this leg.
    var vehicleSpeed: Double { isBoat(leg) ? Settings.boatSpeed : Settings.vehicleSpeed }

    /// One bad position is not enough to say that someone is off the line.
    func hasPositions(since condition: Condition) -> Bool {
        guard let start = since[condition] else { return false }
        return trail.count { $0.at >= start } >= Settings.offPositions
    }
}

struct Stretch {
    var first: Fix
    var last: Fix

    var time: TimeInterval { last.at.timeIntervalSince(first.at) }
    /// Metres in a straight line.
    var way: Double { first.coordinate.distance(to: last.coordinate) }
}

extension Fix {
    /// The least speed that explains two positions, each somewhere in its circle.
    fileprivate func speedNeeded(to next: Fix) -> Double {
        let way = max(0, coordinate.distance(to: next.coordinate) - accuracy - next.accuracy)
        return way / max(1, next.at.timeIntervalSince(at))
    }
}
