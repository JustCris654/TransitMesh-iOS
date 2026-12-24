import Domain
import Foundation

/// The next corner, and those that follow it at once: they are told together.
public struct Turns: Hashable, Codable, Sendable {
    /// To the first one. `nil`: it is here.
    public var metres: Int?
    /// Never empty.
    public var steps: [WalkStep]

    init(metres: Double, steps: [WalkStep]) {
        self.metres = metres < Settings.turnNow ? nil : tens(metres)
        self.steps = steps
    }
}

/// The street, bridge or square that the traveller is on.
public struct Street: Hashable, Codable, Sendable {
    public var name: String
    /// The way has no name of its own: this is the street next to it.
    public var isAlongside: Bool
}

/// The side of a stop or of the destination.
public enum Side: String, Codable, Sendable { case left, right }

/// A step of a walk and where it starts on its path.
struct Corner: Equatable {
    /// In the steps of the walk.
    var index: Int
    var along: Double
    var step: WalkStep

    /// The backend tells apart where a street with a name begins from what somebody has to do.
    var isToDo: Bool { step.action != .depart && step.action != .carryOn }
}

extension Guide {
    private func corners(ofLegAt index: Int) -> [Corner] {
        guard case .walk(let steps) = journey.legs[index].kind else { return [] }
        let alongs = tracks[index].path.alongs
        guard let last = alongs.indices.last else { return [] }
        return steps.enumerated().map { Corner(index: $0, along: alongs[min($1.start, last)], step: $1) }
    }

    /// The next corner with those that follow it at once. It is over some metres after it, because positions run ahead, but
    /// before the next one, and then stays over, because they go back and forth.
    var nextCorners: [Corner] {
        let corners = corners(ofLegAt: leg).filter(\.isToDo)
        let first = corners.indices.first { index in
            let toNext = index + 1 < corners.count ? corners[index + 1].along - corners[index].along : .infinity
            return corners[index].along + min(Settings.turnPassed, toNext / 2) >= progress.furthest
        }
        guard let first else { return [] }
        var joined = [corners[first]]
        for corner in corners[(first + 1)...].prefix(Settings.maxJoinedTurns - 1) {
            if corner.along - joined[joined.count - 1].along > Settings.turnJoin || corner.step.action == .arrive { break }
            joined.append(corner)
        }
        return joined
    }

    var street: Street? {
        guard let step = corners(ofLegAt: leg).last(where: { $0.along <= progress.furthest })?.step, let name = step.name
        else { return nil }
        return Street(name: name, isAlongside: step.isNameOfStreetAlongside)
    }

    func turns(_ corners: [Corner]) -> Turns? {
        guard let first = corners.first else { return nil }
        return Turns(metres: first.along - (progress.along ?? 0), steps: corners.map(\.step))
    }

    /// The first corners of the walk after a ride, for who gets off: they are over before that is sure. `nil` when there are
    /// none, or no walk.
    var firstTurns: Turns? {
        guard leg + 1 < journey.legs.count else { return nil }
        let first = corners(ofLegAt: leg + 1)
            .filter { $0.isToDo && $0.step.action != .arrive && $0.along <= Settings.firstTurns }
            .prefix(Settings.maxJoinedTurns)
        return first.first.map { Turns(metres: $0.along, steps: first.map(\.step)) }
    }
}

extension WalkStep.Direction {
    var side: Side? {
        switch self {
        case .left, .slightLeft, .sharpLeft: .left
        case .right, .slightRight, .sharpRight: .right
        case .straight: nil
        }
    }
}
