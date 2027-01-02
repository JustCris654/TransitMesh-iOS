import Domain
import Foundation

// What can be read from the state, for the decisions and for the screen.

extension Guide {
    func seconds(since date: Date) -> TimeInterval { now.timeIntervalSince(date) }
    func seconds(until date: Date) -> TimeInterval { date.timeIntervalSince(now) }

    var currentLeg: Leg { journey.legs[leg] }
    var track: LegTrack { tracks[leg] }

    /// The ride under way or the next one, `nil` when none is left.
    var rideIndex: Int? { ride(after: leg - 1) }

    func ride(after index: Int) -> Int? { journey.legs[(index + 1)...].firstIndex { $0.ride != nil } }
    func ride(before index: Int) -> Int? { journey.legs[..<index].lastIndex { $0.ride != nil } }

    public var isAboard: Bool { phase == .ride || phase == .off }

    // MARK: Position

    /// The last position that counts.
    var fix: Fix? { trail.last }

    public var hasSignal: Bool { fix.map { seconds(since: $0.at) <= Settings.noSignal } ?? false }

    var placeNow: Coordinate? { hasSignal ? fix?.coordinate : nil }

    /// The last position, unless it is older than this phase: then a ride without a signal can be between the two.
    var fixOfPhase: Fix? { fix.flatMap { $0.at >= phaseSince - Settings.noSignal ? $0 : nil } }

    /// How far beside its line the current leg still counts as followed.
    var besideLimit: Double { besideLimit(of: leg, for: fix) }

    func besideLimit(of index: Int, for fix: Fix?) -> Double {
        guard tracks[index].isExact else { return .infinity }
        let limit = journey.legs[index].mode == .walk ? Settings.offPath : Settings.besideLine
        return max(limit, Settings.besideAccuracy * (fix?.accuracy ?? 0) + Settings.besideRoad)
    }

    /// Before the first position on a leg nobody is on its line.
    var beside: Double { progress.beside ?? .infinity }

    var isOffLine: Bool { beside > besideLimit }

    /// On the line of the current leg, with a position that says so.
    var isOnLine: Bool { hasSignal && progress.along != nil && !isOffLine }

    // MARK: Rides

    /// Why nobody can take the ride. That its feed does not have it any more is no reason: with a new timetable its vehicle
    /// still comes, under another id.
    func refusal(of index: Int) -> Message.GivingUp? {
        switch journey.legs[index].ride?.refusal {
        case .canceled: .canceled
        case .startSkipped: .startSkipped
        case .endSkipped: .endSkipped
        case .unknown, .missed, nil: nil
        }
    }

    func isCanceled(_ index: Int) -> Bool { refusal(of: index) != nil }

    func departure(of index: Int) -> Date { journey.legs[index].departure.best.instant }

    /// When the traveller gets off a ride: on board, by where the vehicle is.
    func arrival(of index: Int) -> Date {
        let isShifted = abs(progress.lag) >= Settings.lag && isMeasured(index)
        return journey.legs[index].arrival.best.instant + (isShifted ? progress.lag : 0)
    }

    /// The position of the traveller is that of the vehicle. Also where the same train goes on as other rides, when only the
    /// timetable knows those: else their times have the delay already.
    func isMeasured(_ index: Int) -> Bool {
        guard isAboard, index >= leg else { return false }
        return index == leg || (index <= exitLeg && journey.legs[index].ride?.state == .timetable)
    }

    /// Only the traveller knows whether they are on the ride: past the stop but not on the move yet, or without a signal long
    /// after the departure, and after they said that they still wait.
    var isAboardUnknown: Bool {
        guard let index = rideIndex, !isAboard else { return false }
        let isPastStop = phase == .board && isOnLine && (progress.along ?? 0) - track.boardAlong >= Settings.boarded
        let waits = phase == .wait ? atStopSince ?? .distantPast : .distantPast
        return isPastStop || (!hasSignal && now >= max(departure(of: index), waits) + Settings.goneAfter)
    }

    /// "Aspetto il prossimo", for a ride that has left without them.
    func canWaitForNext(_ index: Int) -> Bool { isDue(index) && nextDeparture(after: index, ready: now) != nil }

    /// Metres along the ride: measured, or without a signal where the vehicle is due.
    var rideAlong: Double {
        if hasSignal, let along = progress.along { return along }
        return max(progress.along ?? track.boardAlong, min(track.alightAlong, track.along(at: now - progress.lag)))
    }

    /// The stops of the vehicle under way where there is time to press the button, in the stops of its track.
    var stopsToCome: [Int] {
        let (track, along) = (track, rideAlong)
        return track.stops.indices.filter {
            $0 > track.board && !track.stops[$0].isSkipped && track.stops[$0].along > along + Settings.button
        }
    }

    var nextStop: Int? { stopsToCome.first }

    /// Stops still to come up to the one to get off at, that one included.
    var stopsLeft: Int {
        let (track, along) = (track, rideAlong)
        return max(1, track.calls.count { $0.along + Settings.passedStop > along })
    }

    /// The leg on which the traveller gets off the vehicle under way: a train can go on as other rides.
    public var exitLeg: Int { exitLeg(of: leg) }

    private func exitLeg(of index: Int) -> Int {
        var index = index
        while goesOn(after: index) { index += 1 }
        return index
    }

    var exit: Exit {
        let index = exitLeg
        let onward = index > leg ? exit(of: leg + 1).stopsLeft : 0
        return Exit(stop: journey.legs[index].to, stopsLeft: stopsLeft + onward)
    }

    /// Of a ride to come, with all its stops.
    func exit(of index: Int) -> Exit {
        let last = exitLeg(of: index)
        return Exit(stop: journey.legs[last].to, stopsLeft: tracks[index...last].map(\.calls.count).reduce(0, +))
    }

    /// Near enough to the stop to get off at to say "here": some feeds have its point far from the line.
    var isAtExit: Bool {
        if track.isExact, isOnLine, abs((progress.along ?? 0) - track.alightAlong) <= Settings.hereMax { return true }
        return fix.map { $0.coordinate.distance(to: currentLeg.to.coordinate) <= Settings.hereMax } ?? false
    }

    /// The ride after this one is the same train: nobody gets off between the two. By the timetable, because only one of them
    /// can have real-time data. Of a train that splits, the parts have the same number too, but none ends where the other
    /// calls.
    func goesOn(after index: Int) -> Bool {
        guard index >= 0, index + 1 < journey.legs.count else { return false }
        let (leg, next) = (journey.legs[index], journey.legs[index + 1])
        guard leg.isSameTrain(as: next) else { return false }
        let stay = (next.departure.scheduled ?? next.departure.best).instant
            .timeIntervalSince((leg.arrival.scheduled ?? leg.arrival.best).instant)
        guard abs(stay) <= Settings.stayOnTime, leg.to.coordinate.distance(to: next.from.coordinate) <= Settings.sameStation
        else { return false }
        func callsAtEnd(_ stops: [LegTrack.Stop], of others: [LegTrack.Stop]) -> Bool {
            guard let end = others.last?.coordinate else { return false }
            return stops.contains { $0.coordinate.distance(to: end) <= Settings.sameStation }
        }
        let (stops, others) = (tracks[index].stops, tracks[index + 1].stops)
        return callsAtEnd(others, of: stops) || callsAtEnd(stops, of: others)
    }

    /// Whether a journey that was found begins on the vehicle under way.
    func beginsAboard(_ other: Journey) -> Bool {
        guard isAboard, let own = currentLeg.ride, let first = other.legs[0].ride else { return false }
        return first.run == own.run || other.legs[0].isSameTrain(as: currentLeg)
    }

    /// Where to get off the vehicle under way for a journey that was found. `nil`: it does not begin there.
    public func exit(for other: Journey) -> LegEnd? {
        guard beginsAboard(other) else { return nil }
        let legs = other.legs
        // A train can go on as another ride there too.
        let joints = legs.indices.dropLast().prefix { legs[$0].isSameTrain(as: legs[$0 + 1]) }
        return legs[joints.count].to
    }

    // MARK: Changes

    /// Seconds from getting off a ride to being at the stop of the one after it.
    func walk(after index: Int) -> TimeInterval {
        journey.legs[(index + 1)..<(ride(after: index) ?? journey.legs.count)].map(\.duration).reduce(0, +)
    }

    /// What there is between getting off and the departure of a ride.
    func changeTime(before index: Int) -> ChangeTime? {
        guard let before = ride(before: index) else { return nil }
        let walk = walk(after: before)
        return ChangeTime(
            minutes: minutes(departure(of: index).timeIntervalSince(arrival(of: before))),
            walking: walk >= Settings.tight ? minutes(walk) : nil)
    }

    // MARK: On foot

    /// What the traveller walks to: the end of the walk, or the stop they went away from.
    var goal: LegEnd { currentLeg.mode == .walk ? currentLeg.to : currentLeg.from }

    /// Three new walks in a few minutes: whoever goes another way does not want to hear about it.
    var isQuiet: Bool { reroutes.count { seconds(since: $0) <= Settings.quietWithin } >= Settings.quietAfter }

    /// The first thing to do on a walk that begins behind, until there is progress on it.
    var isTurningBack: Bool {
        progress.isBehind && progress.furthest - (progress.entry?.along ?? 0) < Settings.turnBack
    }

    /// Metres left of the current walk. All of it before the first position on it.
    var walkLeft: Double {
        let isWalk = currentLeg.mode == .walk
        if phase == .walk, isWalk, let along = progress.along, !isOffLine { return track.path.length - along }
        if phase == .walk, let fixOfPhase { return fixOfPhase.coordinate.distance(to: goal.coordinate) * Settings.detour }
        return isWalk ? Double(currentLeg.distance) : 0
    }

    /// When the walk under way is over at the pace of the traveller. Without a signal nobody sees it, and it can be past.
    var walkEnd: Date {
        let seen = progress.along != nil && !isOffLine ? progress.measuredAt : fixOfPhase?.at
        return (seen ?? phaseSince) + walkLeft / pace
    }

    /// The same, also for who would leave now.
    var earliestEnd: Date { phase == .walk ? max(now, walkEnd) : now + walkLeft / pace }

    /// Metres a second: the traveller's own pace of the last minute once they are under way, else that of the plan, or the one
    /// that they chose.
    var pace: Double {
        if let ownPace { return ownPace }
        let leg = currentLeg
        return leg.mode == .walk && leg.distance > 0 && leg.duration > 0
            ? Double(leg.distance) / leg.duration : request.options.pace.metresPerSecond
    }

    /// `nil` until the walk is long enough to say.
    var ownPace: Double? {
        guard phase == .walk, let entry = progress.entry, let along = progress.along,
            along - entry.along >= Settings.paceAfter,
            let first = trail.first(where: { $0.at >= entry.at && $0.along != nil }), let start = first.along
        else { return nil }
        let elapsed = progress.measuredAt.timeIntervalSince(first.at)
        guard elapsed >= Settings.paceWindow else { return nil }
        return min(Settings.hurrySpeed, max(Settings.minPace, (along - start) / elapsed))
    }

    /// Seconds from the arrival at the stop to the departure of a ride to come.
    func margin(before index: Int) -> TimeInterval { departure(of: index).timeIntervalSince(earliestEnd) }

    /// When to leave for the first ride.
    func leaveAt(for index: Int) -> Date { departure(of: index) - way(to: index) - spareAtStop(of: index) }

    /// Seconds to be at a stop before the ride.
    func spareAtStop(of index: Int) -> TimeInterval {
        journey.legs[index].mode == .rail ? Settings.trainMargin : Settings.busMargin
    }

    /// Seconds on foot to the first ride. A plan that starts at its stop has none: then from where the traveller is, unless
    /// that is too far to walk.
    func way(to index: Int) -> TimeInterval {
        let planned = journey.legs[..<index].map(\.duration).reduce(0, +)
        guard planned == 0, let fixOfPhase else { return planned }
        let distance = fixOfPhase.coordinate.distance(to: journey.legs[index].from.coordinate)
        return distance > Settings.startMax ? 0 : distance * Settings.detour / pace
    }

    // MARK: The end

    /// For a minimum stay. The arrival shown on screen omits seconds. On arrival the clock stops here even while
    /// the traveller can still undo a correction.
    public var visitArrival: Date? {
        if phase == .done { return phaseSince }
        guard !isOver, loss == nil, !isRestLost, placingSince == nil else { return nil }
        return journeyArrival
    }

    /// When the journey ends, from here on.
    var journeyArrival: Date {
        var time = now
        if phase == .ready, let index = rideIndex { time = max(now, leaveAt(for: index)) }
        for index in leg..<journey.legs.count {
            if journey.legs[index].ride != nil {
                time = max(time, arrival(of: index))
            } else if index == leg {
                time = phase == .walk ? earliestEnd : time + walkLeft / pace
            } else {
                time += journey.legs[index].duration
            }
        }
        return time
    }

    /// They have arrived, or the journey is over for long and nobody ended the guidance: then the app ends it, and the
    /// positions with it.
    public var isOver: Bool { phase == .done || isForgotten }

    private var isForgotten: Bool {
        let planned =
            journey.rides.last.map { arrival(of: $0) + walk(after: $0) }
            ?? journey.legs[journey.legs.count - 1].arrival.best.instant
        // The traveller can be much later than the last ride: on a vehicle that stands on its line, or who set out late.
        let left = journey.legs[(leg + 1)...].map(\.duration).reduce(0, +)
        let here = isAboard ? arrival(of: leg) : phaseSince + currentLeg.duration
        // A phone that lies at home beside the line looks like that too.
        let latest = currentLeg.arrival.best.instant + Settings.maxLag
        return now > max(planned, min(here, latest) + left) + Settings.forgotten
    }
}

extension LegTrack {
    /// The stops of the ride after the first one.
    var ridden: ArraySlice<Stop> { stops.isEmpty ? [] : stops[(board + 1)..<(alight + 1)] }

    /// Those to count for the traveller. That the last one is skipped takes two answers to believe.
    var calls: [Stop] { ridden.dropLast().filter { !$0.isSkipped } + ridden.suffix(1) }
}

extension Leg {
    /// Two feeds, or two versions of a timetable, can have a part each of one train.
    func isSameTrain(as other: Leg) -> Bool {
        guard mode == .rail, other.mode == .rail, let number = ride?.trainNumber else { return false }
        return number == other.ride?.trainNumber
    }
}
