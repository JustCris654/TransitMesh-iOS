import Foundation

public struct JourneyRequest: Hashable, Codable, Sendable {
    public enum Time: Hashable, Codable, Sendable {
        case now
        case departure(Date)
        case arrival(Date)
    }

    public var origin: Coordinate
    public var destination: Coordinate
    public var time: Time
    public var options: JourneyOptions

    public init(origin: Coordinate, destination: Coordinate, time: Time = .now, options: JourneyOptions = JourneyOptions()) {
        self.origin = origin
        self.destination = destination
        self.time = time
        self.options = options
    }
}

public struct JourneyOptions: Hashable, Codable, Sendable {
    public enum Pace: String, Codable, CaseIterable, Sendable {
        case slow, normal, fast

        public var metresPerSecond: Double {
            switch self {
            case .slow: 0.9
            case .normal: 1.3
            case .fast: 1.7
            }
        }
    }

    /// Public transport not to use.
    public var avoided: Set<Mode>
    /// Shared vehicles that the journey may use.
    public var shared: Set<Mode>
    /// `nil`: no limit.
    public var maxChanges: Int?
    /// Metres to the first stop, and from the last one.
    public var maxWalk: Int
    public var pace: Pace

    public init(
        avoided: Set<Mode> = [], shared: Set<Mode> = [], maxChanges: Int? = nil, maxWalk: Int = 1000, pace: Pace = .normal
    ) {
        self.avoided = avoided
        self.shared = shared
        self.maxChanges = maxChanges
        self.maxWalk = maxWalk
        self.pace = pace
    }
}

public struct JourneyPlan: Hashable, Codable, Sendable {
    public var journeys: [Journey]
    public var silentFeeds: [String]
    public var expiredFeeds: [String]
    public var receivedAt: Date

    public init(journeys: [Journey], silentFeeds: [String], expiredFeeds: [String], receivedAt: Date) {
        self.journeys = journeys
        self.silentFeeds = silentFeeds
        self.expiredFeeds = expiredFeeds
        self.receivedAt = receivedAt
    }
}

/// Complete on its own: it can be saved, and guide without asking anything else.
public struct Journey: Hashable, Codable, Sendable {
    public var departure: ServiceTime
    public var arrival: ServiceTime
    public var changes: Int
    /// Metres on foot.
    public var walk: Int
    /// Never empty. Each one starts where the one before ends; a gap in time is waiting.
    public var legs: [Leg]

    public init(departure: ServiceTime, arrival: ServiceTime, changes: Int, walk: Int, legs: [Leg]) {
        self.departure = departure
        self.arrival = arrival
        self.changes = changes
        self.walk = walk
        self.legs = legs
    }

    public var duration: TimeInterval { arrival.instant.timeIntervalSince(departure.instant) }
}

public struct Leg: Hashable, Codable, Sendable {
    public enum Kind: Hashable, Codable, Sendable {
        /// From the first step, the start, to the last one, the arrival. Can be empty.
        case walk([WalkStep])
        case ride(Ride)
        case shared(Rental)
    }

    public var kind: Kind
    public var from: LegEnd
    public var to: LegEnd
    public var departure: RunTime
    public var arrival: RunTime
    /// Metres.
    public var distance: Int
    /// Can be empty.
    public var path: [Coordinate]

    public init(
        kind: Kind, from: LegEnd, to: LegEnd, departure: RunTime, arrival: RunTime, distance: Int, path: [Coordinate]
    ) {
        self.kind = kind
        self.from = from
        self.to = to
        self.departure = departure
        self.arrival = arrival
        self.distance = distance
        self.path = path
    }

    public var duration: TimeInterval { arrival.best.instant.timeIntervalSince(departure.best.instant) }

    public var mode: Mode {
        switch kind {
        case .walk: .walk
        case .ride(let ride): ride.line.mode
        case .shared(let rental): rental.mode
        }
    }
}

/// One instruction of a walk: there is one where a traveller could take the wrong way. The app writes the sentence.
public struct WalkStep: Hashable, Codable, Sendable {
    public enum Action: String, Codable, Sendable {
        case depart, turn
        /// Nothing to do, a street with a name starts here.
        case carryOn
        case cross, roundabout, stairs, elevator, bridge, underpass, arrive
    }

    public enum Direction: String, Codable, Sendable {
        case straight, slightLeft, left, sharpLeft, slightRight, right, sharpRight
    }

    public enum Way: String, Codable, Sendable {
        case street, pedestrianStreet, square, footway, cycleway, path, steps
    }

    public var action: Action
    /// The turn where the step starts. At the arrival the side of the place. `nil` at the start.
    public var direction: Direction?
    /// What the step goes along, `nil` when it is not known.
    public var way: Way?
    public var name: String?
    /// The way has no name of its own: this is the street next to it.
    public var isNameOfStreetAlongside: Bool
    public var crossedStreet: String?
    public var hasTrafficLights: Bool
    /// The point of the path of the leg where the step starts.
    public var start: Int
    /// Metres.
    public var distance: Int

    public init(
        action: Action, direction: Direction?, way: Way?, name: String?, isNameOfStreetAlongside: Bool, crossedStreet: String?,
        hasTrafficLights: Bool, start: Int, distance: Int
    ) {
        self.action = action
        self.direction = direction
        self.way = way
        self.name = name
        self.isNameOfStreetAlongside = isNameOfStreetAlongside
        self.crossedStreet = crossedStreet
        self.hasTrafficLights = hasTrafficLights
        self.start = start
        self.distance = distance
    }
}

public struct LegEnd: Hashable, Codable, Sendable {
    public enum Kind: Hashable, Codable, Sendable {
        /// A point of the request: the app knows how the traveller calls it.
        case requested
        case stop(StopID)
        case station(SharingStation.ID)
        /// A shared vehicle in the street.
        case street
    }

    public var kind: Kind
    public var name: String
    public var coordinate: Coordinate

    public init(kind: Kind, name: String, coordinate: Coordinate) {
        self.kind = kind
        self.name = name
        self.coordinate = coordinate
    }
}

public struct Ride: Hashable, Codable, Sendable {
    public struct Pass: Hashable, Codable, Sendable {
        public var stop: Stop
        public var arrival: ServiceTime
        public var departure: ServiceTime
        public var isSkipped: Bool

        public init(stop: Stop, arrival: ServiceTime, departure: ServiceTime, isSkipped: Bool) {
            self.stop = stop
            self.arrival = arrival
            self.departure = departure
            self.isSkipped = isSkipped
        }
    }

    public var run: RunID
    public var line: Line
    public var headsign: String?
    public var trainNumber: String?
    public var state: RunState
    /// Between the first and the last stop, both left out.
    public var passes: [Pass]
    public var alerts: [Alert]
    /// Little time for the change before this ride, and the next one arrives much later.
    public var isTightChange: Bool
    public var alternatives: [Alternative]

    public init(
        run: RunID, line: Line, headsign: String?, trainNumber: String?, state: RunState, passes: [Pass], alerts: [Alert],
        isTightChange: Bool, alternatives: [Alternative]
    ) {
        self.run = run
        self.line = line
        self.headsign = headsign
        self.trainNumber = trainNumber
        self.state = state
        self.passes = passes
        self.alerts = alerts
        self.isTightChange = isTightChange
        self.alternatives = alternatives
    }

    /// Another departure for the same ride, of any line.
    public struct Alternative: Hashable, Codable, Sendable {
        public var run: RunID
        public var line: Line
        public var headsign: String?
        public var trainNumber: String?
        public var from: LegEnd
        public var to: LegEnd
        public var departure: ServiceTime
        public var arrival: ServiceTime
        /// It fits between the legs before and after. `false`: what a missed ride costs.
        public var keepsConnections: Bool

        public init(
            run: RunID, line: Line, headsign: String?, trainNumber: String?, from: LegEnd, to: LegEnd, departure: ServiceTime,
            arrival: ServiceTime, keepsConnections: Bool
        ) {
            self.run = run
            self.line = line
            self.headsign = headsign
            self.trainNumber = trainNumber
            self.from = from
            self.to = to
            self.departure = departure
            self.arrival = arrival
            self.keepsConnections = keepsConnections
        }
    }
}
