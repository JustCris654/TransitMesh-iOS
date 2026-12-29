import Domain
import Foundation

/// What stands on the screen: one instruction, and what helps to follow it. The app writes the texts. It changes only when
/// what is written does, so that a Live Activity can follow it.
public struct Screen: Hashable, Sendable {
    public var instruction: Instruction
    /// The traveller has to act now.
    public var isAlert = false
    /// The corrections to offer.
    public var answers: [Answer] = []
}

/// The one thing to do now.
public enum Instruction: Hashable, Sendable {
    /// After a pause, until a position or some seconds tell where the traveller is.
    case locating
    case leave(Leaving)
    case walk(Walking)
    /// Back to the stop that they went away from: there is no path. `by`: when to be there again, `nil` when it is late.
    case goBack(LegEnd, NamedRide, metres: Int, by: ServiceTime?)
    case wait(Waiting)
    /// Past the stop but not on the move yet, or long after the departure without a position: only the traveller knows.
    case askAboard(NamedRide)
    case ride(Riding)
    case getOff(GettingOff)
    case lost(Loss, OtherWays?)
    case arrived

    public struct Leaving: Hashable, Sendable {
        /// Of the journey.
        public var arrival: ServiceTime
        /// At least 1. `nil`: it is time.
        public var minutes: Int?
        public var ride: NamedRide
        /// Minutes on foot to the stop. `nil`: the traveller is there, or too far away to walk.
        public var walking: Int?
        /// For who leaves when it is time, or else now.
        public var spare: Spare
        /// The first corner, once it is time.
        public var turn: Turns?
    }

    public struct Walking: Hashable, Sendable {
        public enum Goal: Hashable, Sendable {
            case destination(arrival: ServiceTime)
            /// The ride leaves from there in so many minutes, `nil` once its time is past.
            case stop(LegEnd, NamedRide, minutes: Int?, Spare)
        }

        public enum Way: Hashable, Sendable {
            /// The walk begins behind the traveller.
            case back
            case turns(Turns)
            /// No corner is left, or none is known. The side of the goal, when the backend knows it.
            case ahead(Side?)
        }

        public var goal: Goal
        public var metres: Int
        public var way: Way
        public var street: Street?
        /// From one ride to the next one: minutes until that leaves, `nil` once its time is past.
        public var change: Int?
        /// The guide does not speak any more: see `Settings.quietAfter`.
        public var isQuiet: Bool
    }

    public struct Waiting: Hashable, Sendable {
        /// Where the vehicle is, by stops.
        public struct Approach: Hashable, Sendable {
            /// Before the stop of the traveller. 0: it is at the last one before it.
            public var stops: Int
            public var measuredAt: Date
        }

        /// A ride that has given way to the next one: who gets on it is followed all the same.
        public struct GivenUp: Hashable, Sendable {
            public var ride: NamedRide
            /// The vehicle was beyond the stop. Else it did not come in time, and still can.
            public var wasSeen: Bool
        }

        public struct Later: Hashable, Sendable {
            public var departure: ServiceTime
            /// `nil`: the same.
            public var otherLine: Line?
        }

        public var stop: LegEnd
        public var ride: NamedRide
        /// 0 for less than one, `nil` once its time is past.
        public var minutes: Int?
        /// The only warning in time for a ride of one stop.
        public var exit: Exit
        public var vehicle: Approach?
        public var givenUp: GivenUp?
        public var later: [Later]
        /// Once the ride itself may not come any more, and nothing else leaves in time.
        public var otherWays: OtherWays?
        /// Of a ride after this one.
        public var change: ChangeWarning?
    }

    public struct Riding: Hashable, Sendable {
        public var ride: NamedRide
        public var exit: Exit
        /// At the stop to get off at, by where the vehicle is.
        public var arrival: ServiceTime
        public var change: ChangeWarning?
    }

    public struct GettingOff: Hashable, Sendable {
        public enum Moment: Hashable, Sendable {
            /// After so many stops, with that one. `isSure`: the position says it, not the clock.
            case after(stops: Int, isSure: Bool)
            case now
            /// The signal comes back after the stop, or nobody got off.
            case passed
        }

        /// What follows. All `nil`: the destination.
        public struct Next: Hashable, Sendable {
            /// Metres on foot.
            public var walk: Int?
            public var ride: NamedRide?
            public var turns: Turns?
        }

        public var ride: NamedRide
        public var stop: LegEnd
        public var moment: Moment
        /// `nil` when it is not sure any more.
        public var next: Next?
        public var change: ChangeWarning?
    }

    /// How the traveller will be at the stop of a ride.
    public enum Spare: Hashable, Sendable {
        case early(minutes: Int)
        case justInTime, tooLate

        init(_ seconds: TimeInterval) {
            self = seconds < 0 ? .tooLate : seconds < Settings.lateRisk ? .justInTime : .early(minutes: wholeMinutes(seconds))
        }
    }

    /// What is wrong with the next change. When its ride is lost, what to do instead.
    public enum ChangeWarning: Hashable, Sendable {
        /// The vehicle does not call at this stop any more. The exit of the instruction is another one.
        case exitSkipped(LegEnd, OtherWays?)
        case tight(ChangeTime)
        /// Or without one of the two stops of the traveller: the refusal of the ride in its leg tells which.
        case canceled(NamedRide, OtherWays?)
        case lost(NamedRide, OtherWays?)
    }

    /// How the search of another way stands.
    public enum OtherWays: Hashable, Sendable {
        case searching, nothingFound
        /// See `Guide.proposals`.
        case found
    }
}

/// A correction, as the traveller would say it now.
public enum Answer: String, Hashable, Sendable {
    case alreadyAboard, aboard, stillAboard
    case atStop, stillAtStop
    /// Not on the ride that has left.
    case waitingForNext
    case gotOff
    case search

    public var tap: Tap {
        switch self {
        case .alreadyAboard, .aboard, .stillAboard: .boarded
        case .atStop, .stillAtStop, .waitingForNext: .atStop
        case .gotOff: .gotOff
        case .search: .search
        }
    }
}

extension Guide {
    public var screen: Screen {
        if placingSince != nil { return Screen(instruction: .locating) }
        if let loss { return screen(of: loss) }
        if phase == .done { return Screen(instruction: .arrived) }
        if phase == .board, marks.contains(.toldBeforeBoarding) {
            return Screen(instruction: .getOff(gettingOff), isAlert: true, answers: [.aboard, .stillAtStop])
        }
        guard let index = rideIndex else { return walking(to: nil) }
        // Nothing was found: they can try again.
        let search: [Answer] = isWayNeeded && proposals?.isEmpty == true ? [.search] : []
        if isAboardUnknown {
            return Screen(
                instruction: .askAboard(named(index)),
                answers: [.aboard, canWaitForNext(index) ? .waitingForNext : .stillAtStop])
        }
        return switch phase {
        case .ready where isLost:
            Screen(instruction: .lost(.missed, otherWays), answers: [.search, .alreadyAboard] + atStopIfNeeded)
        case .ready:
            Screen(
                instruction: .leave(leaving(for: index)), isAlert: now >= leaveAt(for: index) && !isWayNeeded,
                answers: [.alreadyAboard] + atStopIfNeeded)
        case .wait: Screen(instruction: .wait(waiting), answers: [.aboard] + search)
        case .board: Screen(instruction: .wait(waiting), answers: [.aboard, .stillAtStop])
        case .ride:
            Screen(
                instruction: .ride(riding),
                answers: [.gotOff] + (isNearStart ? [.stillAtStop] : []) + search)
        case .off: Screen(instruction: .getOff(gettingOff), isAlert: true, answers: [.gotOff])
        case .walk, .done: walking(to: index)
        }
    }

    private var atStopIfNeeded: [Answer] { marks.contains(.offersAtStop) ? [.atStop] : [] }

    /// Who was taken as on board by mistake is not beyond the next stop yet.
    private var isNearStart: Bool { rideAlong <= track.stops[track.board + 1].along + Settings.passedStop }

    private func screen(of loss: Loss) -> Screen {
        let instruction = Instruction.lost(loss, otherWays)
        return switch loss {
        case .passed: Screen(instruction: instruction, isAlert: true, answers: [.gotOff])
        case .early: Screen(instruction: instruction, answers: [.search, .stillAboard])
        case .offRoute: Screen(instruction: instruction, answers: [.search, .gotOff, .aboard])
        case .missed: Screen(instruction: instruction, answers: [.search, .aboard])
        }
    }

    private func leaving(for index: Int) -> Instruction.Leaving {
        let left = seconds(until: leaveAt(for: index))
        let walk = way(to: index)
        let corner = left > 0 ? nil : nextCorners.first { $0.step.action != .arrive }
        return Instruction.Leaving(
            arrival: arrivalOnClock, minutes: left > 0 ? max(1, wholeMinutes(left)) : nil, ride: named(index),
            walking: walk > 0 ? minutes(walk) : nil,
            spare: .init(min(spareAtStop(of: index), seconds(until: departure(of: index)) - walk)),
            turn: corner.flatMap { turns([$0]) })
    }

    /// `index`: the ride to walk to, `nil` on the last walk.
    private func walking(to index: Int?) -> Screen {
        let metres = tens(walkLeft)
        guard let index else {
            let goal = Instruction.Walking.Goal.destination(arrival: arrivalOnClock)
            return Screen(
                instruction: .walk(walking(to: goal, metres: metres, change: nil)), answers: leg > 0 ? [.stillAboard] : [])
        }
        let ride = journey.legs[index]
        let left = seconds(until: departure(of: index))
        let minutes = left >= 0 ? wholeMinutes(left) : nil
        if currentLeg.mode != .walk {
            let back = left > Settings.busMargin ? ride.departure.best.moved(by: -Settings.busMargin) : nil
            return Screen(
                instruction: .goBack(ride.from, named(index), metres: metres, by: back), answers: atStopIfNeeded + [.aboard])
        }
        let spare = Instruction.Spare(progress.shownMargin ?? margin(before: index))
        let goal = Instruction.Walking.Goal.stop(ride.from, named(index), minutes: minutes, spare)
        let isChange = self.ride(before: leg) != nil
        return Screen(
            instruction: .walk(walking(to: goal, metres: metres, change: isChange ? minutes : nil)),
            answers: atStopIfNeeded + [.aboard])
    }

    private func walking(to goal: Instruction.Walking.Goal, metres: Int, change: Int?) -> Instruction.Walking {
        // Off the path and without the steps only the goal is known.
        let corners = isOnLine ? nextCorners : []
        let way: Instruction.Walking.Way =
            if isTurningBack {
                .back
            } else if let turns = turns(corners), corners[0].step.action != .arrive {
                .turns(turns)
            } else {
                .ahead(corners.first?.step.direction?.side)
            }
        return Instruction.Walking(
            goal: goal, metres: metres, way: way, street: street, change: change, isQuiet: isQuiet)
    }

    private var waiting: Instruction.Waiting {
        let leg = currentLeg
        let left = seconds(until: leg.departure.best.instant)
        // What leaves from another stop of the place is of no use to who stands at this one. For a train a platform is none.
        let later = (leg.ride?.alternatives ?? []).filter {
            $0.departure.best > leg.departure.best && $0.state != .canceled
                && $0.departure.best.instant <= leg.departure.best.instant + Settings.longestWait
                && ($0.from.kind == leg.from.kind
                    || ($0.from.name == leg.from.name && leg.mode == .rail && $0.line.mode == .rail))
        }.prefix(3)
        return Instruction.Waiting(
            stop: leg.from, ride: named(self.leg), minutes: left >= 0 ? wholeMinutes(left) : nil, exit: exit(of: self.leg),
            vehicle: approach,
            givenUp: isGivenUpAtStop(of: self.leg)
                ? givenUp.flatMap { late in
                    NamedRide(late.leg, at: self.leg).map { .init(ride: $0, wasSeen: late.wasSeen) }
                } : nil,
            later: later.map {
                .init(departure: $0.departure.best, otherLine: $0.line.label == leg.ride?.line.label ? nil : $0.line)
            }, otherWays: isWayNeeded && !isChangeLost ? otherWays : nil, change: changeWarning)
    }

    /// `nil` once the vehicle is there, or unknown.
    private var approach: Instruction.Waiting.Approach? {
        guard let vehicle, vehicle.along < track.boardAlong - Settings.passedStop else { return nil }
        let between = track.stops[..<track.board].count { $0.along > vehicle.along + Settings.passedStop }
        return .init(stops: between, measuredAt: vehicle.measuredAt)
    }

    private var riding: Instruction.Riding {
        Instruction.Riding(ride: named(leg), exit: exit, arrival: arrivalOnClock(of: exitLeg), change: changeWarning)
    }

    private var gettingOff: Instruction.GettingOff {
        let isReached = marks.contains(.reachedExit)
        let isHere = isReached && isAtExit
        let isPassed = isReached && !isHere
        return Instruction.GettingOff(
            ride: named(leg), stop: currentLeg.to,
            moment: isPassed ? .passed : isHere ? .now : .after(stops: stopsLeft, isSure: isOnLine),
            next: isPassed || isRestLost ? nil : afterRide, change: isPassed ? nil : changeWarning)
    }

    private var afterRide: Instruction.GettingOff.Next {
        let next = leg + 1 < journey.legs.count ? journey.legs[leg + 1] : nil
        let walk = next.flatMap { $0.mode == .walk && Double($0.distance) > Settings.sameStop ? $0.distance : nil }
        return .init(walk: walk, ride: ride(after: leg).map(named), turns: firstTurns)
    }

    var isChangeLost: Bool { change.map { $0.kind != .tight && $0.isSure } ?? false }

    /// What comes after the ride under way is not that of the plan.
    var isRestLost: Bool { isChangeLost || skippedExit != nil }

    /// Another way is all that there is to say. Before they leave, also when only a later ride is lost: nobody is sent off for
    /// a journey that does not go on.
    public var isLost: Bool { loss != nil || (phase == .ready && isRestLost) }

    /// Why another way is needed, when it is not `loss`: not every instruction says it.
    public var lostRest: Instruction.ChangeWarning? { loss == nil && isRestLost ? changeWarning : nil }

    private var changeWarning: Instruction.ChangeWarning? {
        if let skippedExit { return .exitSkipped(skippedExit, otherWays) }
        guard let change, change.isSure else { return nil }
        return switch change.kind {
        case .exitSkipped: nil
        case .tight: changeTime(before: change.ride).map { .tight($0) }
        case .canceled: .canceled(named(change.ride), otherWays)
        case .lost: .lost(named(change.ride), otherWays)
        }
    }

    private var otherWays: Instruction.OtherWays? {
        if let proposals { return proposals.isEmpty ? .nothingFound : .found }
        return search?.isForJourney == true ? .searching : nil
    }

    /// The arrival at the end of the journey, or at the stop where the traveller gets off the vehicle under way: see
    /// `Message.newArrival`.
    public func arrival(at stop: LegEnd?) -> ServiceTime { stop == nil ? arrivalOnClock : arrivalOnClock(of: exitLeg) }

    /// The arrival of the journey, on the clock of its end.
    private var arrivalOnClock: ServiceTime {
        journey.legs[journey.legs.count - 1].arrival.best.moved(to: journeyArrival).onTheMinute
    }

    func arrivalOnClock(of index: Int) -> ServiceTime {
        journey.legs[index].arrival.best.moved(to: arrival(of: index)).onTheMinute
    }
}

extension ServiceTime {
    func moved(by seconds: TimeInterval) -> ServiceTime { moved(to: instant + seconds) }

    /// With the UTC offset in effect at `instant`, which can differ after a daylight saving time transition.
    fileprivate func moved(to instant: Date) -> ServiceTime {
        var time = self
        time.instant = instant
        return time
    }

    /// Nobody reads the seconds, and those of a vehicle under way change with every position.
    fileprivate var onTheMinute: ServiceTime {
        let minute = (instant.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60
        return ServiceTime(instant: Date(timeIntervalSinceReferenceDate: minute), offset: offset)
    }
}
