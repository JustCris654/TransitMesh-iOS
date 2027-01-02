import Foundation

public struct JourneyRequest: Hashable, Codable, Sendable {
    public enum Time: Hashable, Codable, Sendable {
        case now
        case departure(Date)
        case arrival(Date)

        public var isArrival: Bool { if case .arrival = self { true } else { false } }
    }

    /// The vehicle that the traveller is on.
    public struct OnBoard: Hashable, Codable, Sendable {
        public var run: RunID
        /// The next stop, or the one where it stands and they can still get off. In `Trip.calls`, never the first one.
        public var nextStop: Int

        public init(run: RunID, nextStop: Int) {
            self.run = run
            self.nextStop = nextStop
        }
    }

    public var origin: Coordinate
    public var destination: Coordinate
    /// A stop of the place that the traveller chose as an end, any of them: each stop of that place is then the end
    /// itself, without a walk. `nil`: only the coordinates count, as for an address.
    public var originPlace: StopID?
    public var destinationPlace: StopID?
    public var time: Time
    public var options: JourneyOptions
    /// Every journey then begins with a ride on this vehicle, from where it is at `time`, and not at `origin`. Not for a
    /// search by arrival.
    public var onBoard: OnBoard?
    /// How many seconds after `time` to look for departures, or before it for arrivals. `nil`: what the backend does by
    /// itself, enough for a first list.
    package var window: Int?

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
    public var own: OwnVehicle?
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
    /// In the order of a timetable: see `timetableOrder`. Between two of them none is missing.
    public var journeys: [Journey]
    /// Found already, but others that leave before them are not, or after them on the earlier side: see `End`.
    var beyond: [Journey] = []
    public var silentFeeds: [String]
    public var expiredFeeds: [String]
    public var receivedAt: Date
    var start: End
    var end: End

    /// - Parameter side: where the search has looked, from its time on.
    public init(
        journeys: [Journey], silentFeeds: [String], expiredFeeds: [String], receivedAt: Date, side: Side = .later
    ) {
        start = End(of: journeys, on: .earlier, hasLooked: side == .earlier)
        end = End(of: journeys, on: .later, hasLooked: side == .later)
        self.journeys = []
        self.silentFeeds = silentFeeds
        self.expiredFeeds = expiredFeeds
        self.receivedAt = receivedAt
        take(journeys)
    }
}

/// Complete on its own: it can be saved, and guide without asking anything else.
///
/// Its times are those of its legs, so a journey with new times of its rides is again a journey. See also
/// `changes`, `obstacle` and `updated(with:)`.
public struct Journey: Hashable, Codable, Sendable, Identifiable {
    /// The vehicles, in their order: new times do not make another journey. None when it is all on foot.
    public struct ID: Hashable, Codable, Sendable {
        enum Vehicle: Hashable, Codable, Sendable {
            case run(RunID)
            case shared(Mode)
            case own(Mode)
        }

        let vehicles: [Vehicle]
        /// Who pushes a bicycle to a train and takes it along has the vehicles of who has none.
        let use: OwnVehicle.Use?
    }

    /// Never empty. Each one starts where the one before ends; a gap in time is waiting.
    public var legs: [Leg]
    /// How it uses the own vehicle of its search. `nil`: it does not.
    public var use: OwnVehicle.Use?

    public init(legs: [Leg], use: OwnVehicle.Use? = nil) {
        precondition(!legs.isEmpty, "a journey has at least one leg")
        self.legs = legs
        self.use = use
    }

    public var id: ID {
        ID(
            vehicles: legs.compactMap { leg in
                switch leg.kind {
                case .walk: nil
                case .ride(let ride): .run(ride.run)
                case .shared(let rental): .shared(rental.mode)
                case .own(let ride): .own(ride.mode)
                }
            }, use: use)
    }

    public var departure: ServiceTime { legs[0].departure.best }

    /// `nil` when the journey cannot be made any more: `obstacle` says where it breaks. With a `maybeMissedRide`
    /// it is the arrival of who has got on.
    public var arrival: ServiceTime? { obstacle == nil ? legs[legs.count - 1].arrival.best : nil }

    /// How long it takes, from one clock to the other. `nil` as `arrival`.
    public var minutes: Int? { arrival.map { $0.minutes(from: departure) } }

    /// The journey for who leaves at `now`, when its departure has passed and no timetable binds it: on foot, or with a
    /// shared or an own vehicle. Else `nil`. Usually by whole minutes to keep the displayed duration. For a visit
    /// even the seconds before the next minute can put the return out of reach.
    public func moved(to now: Date, exact: Bool = false) -> Journey? {
        guard rides.isEmpty, now > departure.instant else { return nil }
        if exact { return shifted(by: now.timeIntervalSince(departure.instant)) }
        let late = ServiceTime(instant: now, offset: 0).minutes(from: departure)
        guard late > 0 else { return nil }
        return shifted(by: Double(late * 60))
    }

    private func shifted(by seconds: TimeInterval) -> Journey {
        var journey = self
        for index in legs.indices {
            journey.legs[index].departure.best.instant += seconds
            journey.legs[index].arrival.best.instant += seconds
        }
        return journey
    }

    /// Time on foot.
    public var walking: TimeInterval { legs.filter { $0.mode == .walk }.map(\.duration).reduce(0, +) }

    /// Those of all the rides, once each.
    public var alerts: [Alert] {
        var seen: Set<Alert.ID> = []
        return legs.flatMap { $0.ride?.alerts ?? [] }.filter { seen.insert($0.id).inserted }
    }

    /// It begins with a ride, from a stop of the place that the traveller chose or from the one where they are. The leg
    /// before that ride is no walk, and tells only when to be there: a page begins with the stop.
    public var startsAtStop: Bool { legs.count > 1 && legs[0].isNoWalk && legs[1].ride != nil }

    /// The same for its end.
    public var endsAtStop: Bool { legs.count > 1 && legs[legs.count - 1].isNoWalk && legs[legs.count - 2].ride != nil }

    /// The positions in `legs` of the rides by public transport.
    package var rides: [Int] { legs.indices.filter { legs[$0].ride != nil } }
}

public struct Leg: Hashable, Codable, Sendable {
    public enum Kind: Hashable, Codable, Sendable {
        /// From the first step, the start, to the last one, the arrival. Can be empty.
        case walk([WalkStep])
        case ride(Ride)
        case shared(Rental)
        case own(OwnRide)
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
    /// Of a walk from the stop where the traveller was to another one, for another departure: when they chose it. Every
    /// other walk starts when the leg before it ends.
    package var notBefore: Date?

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

    public var isOnOwnVehicle: Bool { if case .own = kind { true } else { false } }

    /// From a stop to itself, 0 metres in 0 seconds: nothing to show.
    public var isNoWalk: Bool { mode == .walk && distance == 0 && duration == 0 }

    /// `nil` on foot, and on a shared or an own vehicle.
    public var ride: Ride? { if case .ride(let ride) = kind { ride } else { nil } }

    public var mode: Mode {
        switch kind {
        case .walk: .walk
        case .ride(let ride): ride.line.mode
        case .shared(let rental): rental.mode
        case .own(let ride): ride.mode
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
        /// A shared vehicle in the street. Or an own one, where the server knows no parking place.
        case street
        case parking(Parking)
    }

    public struct Platform: Hashable, Codable, Sendable {
        public var stop: StopID
        public var name: String
        /// Shown to passengers there.
        public var code: String?

        public init(stop: StopID, name: String, code: String?) {
            self.stop = stop
            self.name = name
            self.code = code
        }
    }

    public var kind: Kind
    /// Empty in the street, and for a parking place without a name.
    public var name: String
    public var coordinate: Coordinate
    /// Where the vehicle stops instead of at the platform of the timetable. Where it is on the map is not known.
    public var newPlatform: Platform?

    public init(kind: Kind, name: String, coordinate: Coordinate) {
        self.kind = kind
        self.name = name
        self.coordinate = coordinate
    }
}

public struct Ride: Hashable, Codable, Sendable, Identifiable {
    /// The run alone does not tell the rides of a journey apart: a boat that goes round an island can be left, and taken
    /// again where it comes by later. And with another stop to get off at it is another ride: an answer about the one before
    /// would give its last times to this one.
    public struct ID: Hashable, Codable, Sendable {
        let run: RunID
        let board, alight: Int
    }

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

    /// What is known of the ride now.
    public enum State: Hashable, Codable, Sendable {
        /// The times are those of the timetable, and nothing else is known.
        case timetable
        /// The times are predicted or measured. An added run has none of the timetable.
        case live
        case canceled
        /// Its feed does not have the run any more. The times are the last ones known.
        case unknown
        /// For two minutes or more its feed has not answered, or has lost a run that was live. The times are the last ones
        /// known, and `wasLive` says of which kind.
        case unanswered(wasLive: Bool)

        package init(_ state: RunState) {
            switch state {
            case .timetable: self = .timetable
            case .live, .added: self = .live
            case .canceled: self = .canceled
            }
        }
    }

    public var run: RunID
    public var line: Line
    public var headsign: String?
    public var trainNumber: String?
    public var state: State
    /// When the times were last confirmed.
    public var knownAt: Date
    /// The same for the two ends. `.distantPast`: the run is live, but its vehicle has passed this stop by the timetable, and
    /// nobody has predicted when.
    public package(set) var departureKnownAt: Date
    public package(set) var arrivalKnownAt: Date
    /// The vehicle had left the first stop when the app last asked, as far as is known.
    public package(set) var isGone = false
    /// It has arrived, and is not asked for any more. Until then the arrival can still move.
    package var isOver = false
    /// Positions of the two stops in `Trip.calls`: a run can call twice at the same stop.
    public var board: Int
    public var alight: Int
    /// The vehicle runs, but does not stop where the traveller gets on, or off.
    package var skipsStart = false
    package var skipsEnd = false
    /// Between the first and the last stop, both left out.
    public var passes: [Pass]
    /// The one that runs it, as it was last seen. `nil`: its feed does not say.
    public package(set) var vehicle: Vehicle?
    public var alerts: [Alert]
    /// The timetable says that it takes a bicycle that is not folded. `false`: it says no, or nothing, as most do. `nil` in a
    /// journey that an older version of the app has saved.
    public package(set) var takesBicycles: Bool?
    /// The backend says that there is little time for the change before this ride, and that the next one arrives much
    /// later. A part of what `Journey.changes` tells.
    package var isTightChange: Bool
    /// As the backend gave them: see `Journey.alternatives(forRideAt:at:)`.
    package var alternatives: [Alternative]

    public var id: ID { ID(run: run, board: board, alight: alight) }

    public init(
        run: RunID, line: Line, headsign: String?, trainNumber: String?, state: State, knownAt: Date, board: Int, alight: Int,
        passes: [Pass], alerts: [Alert], isTightChange: Bool, alternatives: [Alternative]
    ) {
        self.run = run
        self.line = line
        self.headsign = headsign
        self.trainNumber = trainNumber
        self.state = state
        self.knownAt = knownAt
        departureKnownAt = knownAt
        arrivalKnownAt = knownAt
        self.board = board
        self.alight = alight
        self.passes = passes
        self.alerts = alerts
        self.isTightChange = isTightChange
        self.alternatives = alternatives
    }

    /// Whether to show the times as live: not when they were last confirmed too long ago.
    public func isLive(at now: Date) -> Bool {
        state == .live && now.timeIntervalSince(knownAt) <= RunState.liveLimit
    }

    /// Another departure for the same ride, of any line. It can leave from another stop of the place, and end at another one.
    public struct Alternative: Hashable, Codable, Sendable {
        public var run: RunID
        public var line: Line
        public var headsign: String?
        public var trainNumber: String?
        public var from: LegEnd
        public var to: LegEnd
        public var departure: RunTime
        public var arrival: RunTime
        public var state: State
        /// When the times were last confirmed: others than those of the ride, which is asked for more often.
        public var knownAt: Date
        /// Positions of `from` and `to` in `Trip.calls`.
        public var board: Int
        public var alight: Int
        /// Seconds to `from`, counted from where the ride before ends, or from the start of the journey. For who was already
        /// on the way to the stop of the present ride when the backend was asked, by way of that stop. `nil`: not known, in
        /// a journey that an older version of the app has saved.
        public var walkBefore: TimeInterval?
        /// Seconds from `to` to the next ride, or to the destination.
        public var walkAfter: TimeInterval
        /// It fits between the legs before and after. `false`: what a missed ride costs. As the backend said it of the rides of
        /// then: see `Journey.keepsConnections(_:forRideAt:)`.
        public var keepsConnections: Bool

        public init(
            run: RunID, line: Line, headsign: String?, trainNumber: String?, from: LegEnd, to: LegEnd, departure: RunTime,
            arrival: RunTime, state: State, knownAt: Date, board: Int, alight: Int, walkBefore: TimeInterval? = nil,
            walkAfter: TimeInterval, keepsConnections: Bool
        ) {
            self.run = run
            self.line = line
            self.headsign = headsign
            self.trainNumber = trainNumber
            self.from = from
            self.to = to
            self.departure = departure
            self.arrival = arrival
            self.state = state
            self.knownAt = knownAt
            self.board = board
            self.alight = alight
            self.walkBefore = walkBefore
            self.walkAfter = walkAfter
            self.keepsConnections = keepsConnections
        }
    }
}
