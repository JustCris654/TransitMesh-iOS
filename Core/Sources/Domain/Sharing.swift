import Foundation

public struct SharingSystem: Hashable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var modes: [Mode]
    public var url: URL?
    public var licence: Licence?
    public var area: Area?
    public var updatedAt: Date?

    public init(id: String, name: String, modes: [Mode], url: URL?, licence: Licence?, area: Area?, updatedAt: Date?) {
        self.id = id
        self.name = name
        self.modes = modes
        self.url = url
        self.licence = licence
        self.area = area
        self.updatedAt = updatedAt
    }
}

/// What can be rented: a vehicle in the street, or a kind of vehicle at a station.
public struct Rental: Hashable, Codable, Sendable {
    public var systemID: String
    public var systemName: String
    public var mode: Mode
    /// `nil` at a station.
    public var vehicleID: String?
    public var isMotorized: Bool
    /// Metres that it can still go.
    public var range: Int?
    /// Opens the vehicle in the app of the operator, else on its site.
    public var link: URL?
    /// As the operator describes it. `nil` also when that tells no number, such as "Visit our website".
    public var price: String?

    public init(
        systemID: String, systemName: String, mode: Mode, vehicleID: String?, isMotorized: Bool, range: Int?, link: URL?,
        price: String?
    ) {
        self.systemID = systemID
        self.systemName = systemName
        self.mode = mode
        self.vehicleID = vehicleID
        self.isMotorized = isMotorized
        self.range = range
        self.link = link
        self.price = price
    }
}

public struct SharedVehicle: Hashable, Codable, Sendable {
    public var coordinate: Coordinate
    public var rental: Rental

    public init(coordinate: Coordinate, rental: Rental) {
        self.coordinate = coordinate
        self.rental = rental
    }
}

public struct SharingStation: Hashable, Codable, Sendable, Identifiable {
    public struct ID: Hashable, Codable, Sendable {
        public var system: String
        public var station: String

        public init(system: String, station: String) {
            self.system = system
            self.station = station
        }
    }

    public var id: ID
    public var name: String
    public var coordinate: Coordinate
    /// What can be rented now.
    public var available: [Mode: Int]
    /// `nil` when the operator does not say.
    public var freeDocks: Int?
    public var isRenting: Bool
    public var isReturning: Bool

    public init(
        id: ID, name: String, coordinate: Coordinate, available: [Mode: Int], freeDocks: Int?, isRenting: Bool, isReturning: Bool
    ) {
        self.id = id
        self.name = name
        self.coordinate = coordinate
        self.available = available
        self.freeDocks = freeDocks
        self.isRenting = isRenting
        self.isReturning = isReturning
    }
}

public struct Licence: Hashable, Codable, Sendable {
    public var name: String
    public var url: URL?
    /// The text to show with the data.
    public var attribution: String

    /// The server puts a direct source URL first when the credit must appear alongside the data.
    public var directSource: URL? {
        guard let first = attribution.split(separator: " ").first,
            let url = URL(string: String(first)), url.scheme?.lowercased() == "https",
            url.host != nil, url.user == nil, url.password == nil
        else { return nil }
        return url
    }

    public init(name: String, url: URL?, attribution: String) {
        self.name = name
        self.url = url
        self.attribution = attribution
    }
}

/// What the backend covers.
public struct Coverage: Hashable, Codable, Sendable {
    public struct Feed: Hashable, Codable, Sendable, Identifiable {
        public var id: String
        public var name: String
        /// First and last day of the timetable, `YYYY-MM-DD`.
        public var validFrom: String
        public var validTo: String
        /// Around its stops. `nil` when none can be reached on foot.
        public var area: Area?
        public var licence: Licence?
        public var modes: [Mode]

        public init(
            id: String, name: String, validFrom: String, validTo: String, area: Area?, licence: Licence?, modes: [Mode]
        ) {
            self.id = id
            self.name = name
            self.validFrom = validFrom
            self.validTo = validTo
            self.area = area
            self.licence = licence
            self.modes = modes
        }
    }

    /// Where a journey can start or end.
    public var area: Area
    public var timeZone: TimeZone
    public var feeds: [Feed]
    /// The ids of the feeds that the server should have and runs without: their stops and trips are in no answer.
    public var missingFeeds: [String]
    /// Texts that a map of this data must show.
    public var attributions: [String]
    /// What a search can do with an own vehicle: nothing with one that is not here.
    public var ownVehicles: [Mode: Set<OwnVehicle.Use>]

    public init(
        area: Area, timeZone: TimeZone, feeds: [Feed], missingFeeds: [String], attributions: [String],
        ownVehicles: [Mode: Set<OwnVehicle.Use>]
    ) {
        self.area = area
        self.timeZone = timeZone
        self.feeds = feeds
        self.missingFeeds = missingFeeds
        self.attributions = attributions
        self.ownVehicles = ownVehicles
    }
}
