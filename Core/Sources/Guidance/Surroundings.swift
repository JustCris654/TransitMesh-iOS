import Domain
import Foundation

// What stands around the instruction: notes, the question after a pause, the traveller on the map, the stops of the ride.

/// What the guide does not know, or cannot do now.
public enum Note: Hashable, Sendable {
    /// The positions that come are too coarse to follow somebody.
    case coarsePosition
    /// Without a signal on board: by the times.
    case byClock
    /// Without a signal on foot: the map shows the last position.
    case oldPosition
    /// No position has come yet: it is looked for, or not allowed.
    case noPosition
    case uncertainPosition
    /// The times of the rides are so many minutes old.
    case oldTimes(minutes: Int)
}

/// Where the traveller could be, for the question after a pause.
public enum Whereabouts: Hashable, Sendable {
    case notLeft
    case onFoot(to: LegEnd)
    case atStop(LegEnd)
    case aboard(NamedRide)
}

/// The traveller on the map.
public struct TravellerMark: Hashable, Sendable {
    public var coordinate: Coordinate
    public var accuracy: Double
    /// Degrees clockwise from north, from the movement. `nil` for who stands.
    public var course: Double?
    /// The last known position, not where the traveller is.
    public var isOld: Bool
}

/// The stop that was left last and those to come.
public struct StopsAhead: Hashable, Sendable {
    public struct Stop: Hashable, Sendable {
        public var name: String
        public var time: ServiceTime
        public var isPassed: Bool
        public var isSkipped: Bool
        /// Of its ride, in `Guide.journey`: a train can go on as another one.
        public var leg: Int
    }

    public var stops: [Stop]
    /// How far between the first two the vehicle is, from 0 to 1.
    public var share: Double
}

extension Guide {
    public var notes: [Note] {
        var notes: [Note] = []
        if !hasSignal, phase != .done, placingSince == nil {
            let isCoarse = coarseAt.map { seconds(since: $0) <= Settings.noSignal } ?? false
            notes.append(isCoarse ? .coarsePosition : isAboard ? .byClock : fix == nil ? .noPosition : .oldPosition)
        }
        if hasSignal, let fix, fix.accuracy > Settings.goodAccuracy { notes.append(.uncertainPosition) }
        let age = seconds(since: newsAt)
        if !isOver, rideIndex != nil, age > Settings.staleNews {
            notes.append(.oldTimes(minutes: minutes(age)))
        }
        return notes
    }

    public func whereabouts(_ placement: Placement) -> Whereabouts {
        let leg = journey.legs[placement.leg]
        return switch placement.phase {
        case .ride, .off: .aboard(named(placement.leg))
        case .wait, .board: .atStop(leg.from)
        case .ready: .notLeft
        case .walk, .done: .onFoot(to: leg.to)
        }
    }

    /// Where the next corner is, for the map.
    public var turnPoint: Coordinate? {
        guard currentLeg.mode == .walk, phase == .ready || phase == .walk, let corner = nextCorners.first,
            corner.step.action != .arrive
        else { return nil }
        return track.path.point(at: corner.along)
    }

    /// `nil` before the first position. On board, a good position sits on the line.
    public var mark: TravellerMark? {
        guard let fix else { return nil }
        let isOnRide = isAboard && fix.accuracy <= Settings.goodAccuracy && isOnLine && track.isExact
        let place = isOnRide ? track.path.point(at: rideAlong) : nil
        let from = trail.first { fix.at.timeIntervalSince($0.at) <= Settings.courseWindow } ?? fix
        // The positions of who stands still wander too. Off the path nothing tells them from those of a walker.
        let isOnWay =
            isAboard || fix.along == nil
            || from.along.map { (fix.along ?? 0) - $0 >= Settings.courseAlong } ?? false
        let least =
            isOnWay ? max(Settings.courseMin, fix.accuracy / 2) : max(Settings.courseSure, 2 * fix.accuracy)
        let isMoving = from.coordinate.distance(to: fix.coordinate) >= least
        return TravellerMark(
            coordinate: place ?? fix.coordinate, accuracy: fix.accuracy,
            course: isMoving ? from.coordinate.course(to: fix.coordinate) : nil, isOld: !hasSignal)
    }

    /// Of the ride under way, `nil` before and after it.
    public var stopsAhead: StopsAhead? {
        guard isAboard else { return nil }
        let (track, along) = (track, max(rideAlong, track.boardAlong))
        let ridden = Array(track.stops[track.board...track.alight])
        // As `stopsLeft` counts them: a vehicle at a stop has not left it. And where they get off is never behind them here.
        let passed = ridden.dropLast().lastIndex { $0.along + Settings.passedStop <= along } ?? 0
        let shifts = (leg...exitLeg).map { arrival(of: $0).timeIntervalSince(journey.legs[$0].arrival.best.instant) }
        // Of a train that goes on as other rides, the stops of those too.
        let onward = (leg..<exitLeg).flatMap { index in tracks[index + 1].ridden.map { ($0, index + 1) } }
        let share =
            passed + 1 < ridden.count
            ? min(1, (along - ridden[passed].along) / max(1, ridden[passed + 1].along - ridden[passed].along)) : 0
        return StopsAhead(
            stops: (ridden[passed...].map { ($0, leg) } + onward).enumerated().map { index, call in
                .init(
                    name: call.0.name, time: call.0.arrival.moved(by: shifts[call.1 - leg]), isPassed: index == 0,
                    isSkipped: call.0.isSkipped, leg: call.1)
            }, share: share)
    }
}
