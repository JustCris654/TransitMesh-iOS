import Foundation

/// A run that takes passengers at a stop.
public struct Departure: Hashable, Codable, Sendable, Identifiable {
    public struct ID: Hashable, Codable, Sendable {
        public var run: RunID
        public var stop: StopID
        /// A circular line leaves twice from the same stop. `nil` for an added run, whose predicted times change.
        public var scheduled: Date?
        public var returns: Int
    }

    public var run: RunID
    public var stop: StopID
    public var line: Line
    /// Where it goes.
    public var headsign: String?
    /// The public number of a train.
    public var trainNumber: String?
    public var time: RunTime
    public var state: RunState
    /// Without a scheduled time: how often the run leaves from this stop again. Counted from the last departure,
    /// so that the others keep their id when the first one has left.
    public var returns: Int

    public init(
        run: RunID, stop: StopID, line: Line, headsign: String?, trainNumber: String? = nil, time: RunTime, state: RunState,
        returns: Int = 0
    ) {
        self.run = run
        self.stop = stop
        self.line = line
        self.headsign = headsign
        self.trainNumber = trainNumber
        self.time = time
        self.state = state
        self.returns = returns
    }

    public var id: ID { ID(run: run, stop: stop, scheduled: time.scheduled?.instant, returns: returns) }
}

/// The next departures of a group of stops.
public struct DepartureBoard: Hashable, Codable, Sendable {
    /// By best known time, canceled ones included.
    public var departures: [Departure]
    public var alerts: [Alert]
    /// The feeds that did not answer: their stops have no departures here, which does not mean no service.
    public var silentFeeds: [String]
    /// The feeds without a timetable for this day.
    public var expiredFeeds: [String]
    public var receivedAt: Date

    public init(departures: [Departure], alerts: [Alert], silentFeeds: [String], expiredFeeds: [String], receivedAt: Date) {
        self.departures = departures
        self.alerts = alerts
        self.silentFeeds = silentFeeds
        self.expiredFeeds = expiredFeeds
        self.receivedAt = receivedAt
    }
}

public struct Alert: Hashable, Codable, Sendable, Identifiable {
    public struct ID: Hashable, Codable, Sendable {
        public var feed: String
        public var alert: String

        public init(feed: String, alert: String) {
            self.feed = feed
            self.alert = alert
        }
    }

    public enum Effect: String, Codable, Sendable {
        case noService, reducedService, significantDelays, detour, additionalService, modifiedService, stopMoved, other
    }

    public var id: ID
    /// Text of the operator. Can be empty.
    public var header: String
    public var description: String
    public var url: URL?
    public var effect: Effect
    public var startsAt: ServiceTime?
    public var endsAt: ServiceTime?

    public init(
        id: ID, header: String, description: String, url: URL?, effect: Effect, startsAt: ServiceTime?, endsAt: ServiceTime?
    ) {
        self.id = id
        self.header = header
        self.description = description
        self.url = url
        self.effect = effect
        self.startsAt = startsAt
        self.endsAt = endsAt
    }
}

/// One run with all its stops.
public struct Trip: Hashable, Codable, Sendable {
    public struct Call: Hashable, Codable, Sendable {
        public var stop: Stop
        public var arrival: RunTime
        public var departure: RunTime
        /// `canceled`: the vehicle does not stop here.
        public var state: RunState

        public init(stop: Stop, arrival: RunTime, departure: RunTime, state: RunState) {
            self.stop = stop
            self.arrival = arrival
            self.departure = departure
            self.state = state
        }
    }

    public var run: RunID
    public var line: Line
    public var headsign: String?
    /// A stop can come twice: only the position in the list identifies a call.
    public var calls: [Call]
    /// Can be empty.
    public var path: [Coordinate]
    public var state: RunState
    public var alerts: [Alert]
    /// As `Ride.takesBicycles`.
    public package(set) var takesBicycles = false
    public var receivedAt: Date

    public init(
        run: RunID, line: Line, headsign: String?, calls: [Call], path: [Coordinate], state: RunState, alerts: [Alert],
        receivedAt: Date
    ) {
        self.run = run
        self.line = line
        self.headsign = headsign
        self.calls = calls
        self.path = path
        self.state = state
        self.alerts = alerts
        self.receivedAt = receivedAt
    }
}

public struct Vehicle: Hashable, Codable, Sendable, Identifiable {
    public struct ID: Hashable, Codable, Sendable {
        public var feed: String
        public var vehicle: String

        public init(feed: String, vehicle: String) {
            self.feed = feed
            self.vehicle = vehicle
        }
    }

    public var id: ID
    /// For passengers, such as the number of the bus.
    public var label: String?
    public var coordinate: Coordinate
    /// Degrees clockwise from north.
    public var bearing: Double?
    public var line: LineID?
    public var run: RunID?
    /// The next stop, or the one where it stands.
    public var stop: StopID?
    /// When the position was measured, not when it was received.
    public var measuredAt: Date

    public init(
        id: ID, label: String? = nil, coordinate: Coordinate, bearing: Double? = nil, line: LineID? = nil, run: RunID? = nil,
        stop: StopID? = nil, measuredAt: Date
    ) {
        self.id = id
        self.label = label
        self.coordinate = coordinate
        self.bearing = bearing
        self.line = line
        self.run = run
        self.stop = stop
        self.measuredAt = measuredAt
    }
}
