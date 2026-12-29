import Domain
import Foundation

/// The guidance of a traveller through one journey: a state, and what an event makes of it.
///
/// It reads no clock, no sensor and no network, so a recorded journey can be played again. The journey is the truth about
/// the ride: who moves along the line of the planned ride is on it. The position says where the traveller is, the best known
/// times say when the vehicles come.
public struct Guide: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        /// Not left yet.
        case ready
        case walk, wait
        /// Maybe on the vehicle, maybe not.
        case board
        case ride
        /// Still on board, and the alert to get off was given.
        case off
        case done
    }

    /// With its rides as they stand, and with the ways and departures that took the place of others.
    public internal(set) var journey: Journey
    /// One for each leg.
    var tracks: [LegTrack]
    /// Runs whose trip has other stops now than the ride: their whole line cannot be known.
    var otherVersions: Set<RunID> = []
    /// The search that the journey comes from: new ones differ only in the start.
    public let request: JourneyRequest

    /// The time of the last event.
    public internal(set) var now: Date
    public internal(set) var phase: Phase
    var phaseSince: Date
    /// The leg of `journey` where the traveller is.
    public internal(set) var leg = 0
    var progress = Progress()

    /// The last positions, without a pause between them.
    var trail: [Fix] = []
    /// Jumps that wait for others to agree.
    var doubtful: [Fix] = []
    /// When a position last came that is too coarse to follow somebody.
    var coarseAt: Date?
    /// The train of the underground that left while such positions were elsewhere.
    var notOn: Said.RideKey?
    /// Where the traveller was at the start.
    var origin: Coordinate?
    /// How many positions in a row were at the speed of a vehicle.
    var fastCount = 0

    /// Since when each lasting condition of this phase holds.
    var since: [Condition: Date] = [:]
    /// What has happened in this phase.
    var marks: Set<Mark> = []
    /// When they got to the stop where they wait.
    var atStopSince: Date?

    /// The vehicle of the ride to come, on its line.
    public internal(set) var vehicle: ApproachingVehicle?
    /// The ride that another one has taken the place of: it can still come, late.
    var givenUp: GivenUpRide?
    /// The ride that they lose, as they were told on board, with nothing after it.
    var lostChange: Said.RideKey?
    /// The departure last told to the traveller.
    var toldDeparture: Date?
    /// The arrivals last told: of the last ride, and of the one under way where they get off.
    var toldEnd: Date?
    var toldExit: Date?
    /// When the backend last knew something of the rides.
    var newsAt: Date

    /// Why the journey cannot go on as planned.
    public internal(set) var loss: Loss?
    /// What is looked for: see `needs`.
    var search: Search?
    /// Other journeys to choose from. Empty: none was found.
    public internal(set) var proposals: [Journey]?
    /// When they were found.
    var proposedAt: Date?
    /// The journey may not go on as planned without one of the `proposals`. Else they are only better.
    public internal(set) var isWayNeeded = false
    var change: ChangeProblem?
    /// What only one answer has said of the times of each ride, in the legs.
    var movedOnce: [Int: RideMove] = [:]
    /// Where the vehicle under way does not call any more: the ride goes to another stop now.
    var skippedExit: LegEnd?
    /// When a new walk took the place of the one before.
    var reroutes: [Date] = []

    /// Since when the traveller is looked for from nothing, after a pause.
    var placingSince: Date?
    public internal(set) var question: Question?
    /// Where the traveller was before the clock alone placed them: the first position looks again from there.
    var guess: Guess?
    /// What was said, and is not said again.
    var said: Set<Said> = []
    var standing: StandingAlert?
    /// What the event under way says. Empty between two events.
    var outbox: [Message] = []

    /// `nil` for a journey with a shared vehicle or with the traveller's own, which the guidance does not know how to follow.
    ///
    /// `request` is the search that the journey comes from.
    public init?(_ journey: Journey, from request: JourneyRequest, at now: Date) {
        guard Self.canFollow(journey) else { return nil }
        self.init(following: journey, from: request, at: now)
    }

    init(following journey: Journey, from request: JourneyRequest, at now: Date) {
        self.journey = journey
        self.request = request
        self.now = now
        tracks = journey.legs.map(LegTrack.init)
        (phase, phaseSince, newsAt) = (.ready, now, now)
        // Who starts after the departure is probably on board already.
        if let first = journey.rides.first, now > journey.legs[first].departure.best.instant { placingSince = now }
    }

    /// From when on to offer the guidance, `nil` for a journey that it cannot follow.
    public static func opens(_ journey: Journey) -> Date? {
        canFollow(journey) ? journey.departure.instant - Settings.opens : nil
    }

    static func canFollow(_ journey: Journey) -> Bool {
        // One with the own bicycle on board can have only walks and rides, but not those of who is without it.
        journey.use == nil && journey.legs.allSatisfy { if case .shared = $0.kind { false } else { true } }
    }
}

// MARK: The parts of the state

/// Where the traveller is on a leg. All of it starts anew on another one.
struct Progress: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var at: Date
        var along: Double
    }

    /// Metres from the start of the line, `nil` before the first position on it. On the way back to a stop there is no line.
    var along: Double?
    var measuredAt = Date.distantPast
    var furthest = 0.0
    /// Metres from the line, `nil` before the first position.
    var beside: Double?
    /// The first position of this phase on the leg.
    var entry: Entry?
    /// How late the vehicle of the traveller is on its best known times. Of who still waits, if it left now.
    var lag: TimeInterval = 0
    /// Where the traveller waits: the stop, or where they said that they are at it.
    var waitingAt: Coordinate?
    /// The last step of the walk that was told.
    var toldTurn: Int?
    /// The walk began behind the traveller.
    var isBehind = false
    /// The most seconds to spare that there were on this walk, and those on the screen.
    var bestMargin: TimeInterval?
    var shownMargin: TimeInterval?
    /// The last known way to go on foot.
    var courseAhead: Double?
}

/// A measured position.
struct Fix: Codable, Equatable, Sendable {
    var coordinate: Coordinate
    var accuracy: Double
    var at: Date
    /// Progress on the leg of that moment, when it was on its line.
    var along: Double?
}

/// What must hold for some seconds before it counts.
enum Condition: String, Codable, Sendable {
    case notYet
    case started, notLeft, late, offPath, atStop, arrived
    case standsNearStop, seesArrival
    case away
    case offRoute, leftEarly
    case passed, backAtStop, aside, onFoot, standing
    case absent
    case newEnd, newExit
}

enum Mark: String, Codable, Sendable {
    /// The alert to get off came before it was sure that the traveller is on board.
    case toldBeforeBoarding
    /// The alert came by the clock, without a position.
    case toldByClock
    case reachedExit, reachedDoor
    /// The phase began with their own word that they are on no vehicle.
    case saidOff
    /// The traveller may be at the stop without the guide seeing it.
    case offersAtStop
}

/// Where in the journey the traveller could be.
public struct Placement: Hashable, Codable, Sendable {
    public var phase: Guide.Phase
    public var leg: Int

    public init(phase: Guide.Phase, leg: Int) {
        self.phase = phase
        self.leg = leg
    }
}

/// Asked after a pause.
public struct Question: Hashable, Codable, Sendable {
    public var askedAt: Date
    /// Never empty, the most likely one first.
    public var options: [Placement]
    /// The guide goes on with its guess, and asks only for a correction. Else the traveller picks one.
    public var isClear: Bool
}

struct Guess: Codable, Equatable, Sendable {
    var phase: Guide.Phase
    var leg: Int
    var progress: Progress
    var marks: Set<Mark>

    init(_ guide: Guide) { (phase, leg, progress, marks) = (guide.phase, guide.leg, guide.progress, guide.marks) }
}

public struct ApproachingVehicle: Hashable, Codable, Sendable {
    public var coordinate: Coordinate
    public var measuredAt: Date
    /// Where on its line it is, and the least that it can be: on a road that the line uses twice nobody can say which.
    var along: Double
    var least: Double
}

struct GivenUpRide: Codable, Equatable, Sendable {
    var leg: Leg
    var track: LegTrack
    /// Its vehicle was beyond the stop.
    var wasSeen: Bool
}

public enum Loss: Hashable, Codable, Sendable {
    /// The journey does not go on from here: nothing else leaves in time, or it is too far to walk.
    case missed
    /// Past the stop to get off at. `next`: where there is still time to press the button.
    case passed(next: NextStop?)
    /// Off the vehicle before the right stop.
    case early
    case offRoute

    public struct NextStop: Hashable, Codable, Sendable {
        public var name: String
        var along: Double
    }

    var isPassed: Bool { if case .passed = self { true } else { false } }
}

struct Search: Codable, Equatable, Sendable {
    enum Kind: Codable, Equatable, Sendable {
        /// A new path to where the walk goes.
        case walk
        /// `before`: only what arrives by then is worth a proposal.
        case journey(before: Date?)
    }

    var kind: Kind
    var request: JourneyRequest
    var madeAt: Date

    var isForJourney: Bool { kind != .walk }
}

/// How many seconds later a ride leaves and arrives than another answer has said.
struct RideMove: Codable, Equatable, Sendable {
    var at: Date
    var departure: TimeInterval = 0
    var arrival: TimeInterval = 0
}

/// A ride after the next change that cannot be taken as planned, or only just.
struct ChangeProblem: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case tight, lost, canceled
        /// Of the ride under way: the stop to get off at is skipped.
        case exitSkipped
    }

    /// In the legs.
    var ride: Int
    var kind: Kind
    var saidAt: Date
    var isSure = false

    /// The ride itself cannot be taken.
    var isLoss: Bool { kind == .lost || kind == .canceled }
    var isAboutTime: Bool { kind == .lost || kind == .tight }
}
