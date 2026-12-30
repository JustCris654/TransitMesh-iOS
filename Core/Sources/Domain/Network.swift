import Foundation

/// The ids of a feed are unique only inside that feed.
public struct StopID: Hashable, Codable, Sendable {
    public var feed: String
    public var stop: String

    public init(feed: String, stop: String) {
        self.feed = feed
        self.stop = stop
    }
}

public struct LineID: Hashable, Codable, Sendable {
    public var feed: String
    public var route: String

    public init(feed: String, route: String) {
        self.feed = feed
        self.route = route
    }
}

/// One run of a trip: the same trip on another day is another run.
public struct RunID: Hashable, Codable, Sendable {
    public var feed: String
    public var trip: String
    /// `YYYY-MM-DD`. After midnight it can be the day before.
    public var serviceDate: String

    public init(feed: String, trip: String, serviceDate: String) {
        self.feed = feed
        self.trip = trip
        self.serviceDate = serviceDate
    }
}

public enum Mode: String, Codable, CaseIterable, Sendable {
    case walk, bus, tram, rail, ferry
    case bicycle, scooter, moped, car

    public static let transit: [Mode] = [.rail, .tram, .bus, .ferry]
    public static let shared: [Mode] = [.bicycle, .scooter, .moped, .car]
    public static let own: [Mode] = [.bicycle, .scooter, .car]
}

/// Where vehicles pick up passengers: a platform, one side of the road.
public struct Stop: Hashable, Codable, Sendable, Identifiable {
    public var id: StopID
    public var name: String
    public var coordinate: Coordinate
    /// Shown to passengers at the stop.
    public var code: String?

    public init(id: StopID, name: String, coordinate: Coordinate, code: String? = nil) {
        self.id = id
        self.name = name
        self.coordinate = coordinate
        self.code = code
    }
}

/// What a traveller calls a stop: a station with all its platforms, both sides of the road.
public struct Place: Hashable, Codable, Sendable, Identifiable {
    public var name: String
    /// The town.
    public var locality: String?
    /// Of the main stop.
    public var coordinate: Coordinate
    public var modes: [Mode]
    /// Never empty, the main stop first.
    public var stops: [Stop]
    public var lineCount: Int

    public init(name: String, locality: String? = nil, coordinate: Coordinate, modes: [Mode], stops: [Stop], lineCount: Int) {
        precondition(!stops.isEmpty, "a place has at least one stop")
        self.name = name
        self.locality = locality
        self.coordinate = coordinate
        self.modes = modes
        self.stops = stops
        self.lineCount = lineCount
    }

    /// The main stop. It can change with a new timetable: to keep a place, save this id
    /// and ask the backend which place holds that stop now.
    public var id: StopID { stops[0].id }
}

public struct Line: Hashable, Codable, Sendable, Identifiable {
    public var id: LineID
    public var shortName: String?
    public var longName: String?
    public var mode: Mode
    /// GTFS `route_type`: tells a metro (1) and a cable car (5, 6, 7) from their mode.
    public var routeType: Int
    public var operatorName: String?
    public var color: LineColor?
    public var textColor: LineColor?

    public init(
        id: LineID, shortName: String? = nil, longName: String? = nil, mode: Mode, routeType: Int,
        operatorName: String? = nil, color: LineColor? = nil, textColor: LineColor? = nil
    ) {
        self.id = id
        self.shortName = shortName
        self.longName = longName
        self.mode = mode
        self.routeType = routeType
        self.operatorName = operatorName
        self.color = color
        self.textColor = textColor
    }

    /// What is written on the vehicle, as short as the feed allows.
    public var label: String {
        shortName ?? longName ?? id.route
    }
}

public struct LineColor: Hashable, Codable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// `#RRGGBB`.
    public init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: UInt8(value >> 16), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    /// The three channels as amounts of light, from 0 to 1.
    var linear: (red: Double, green: Double, blue: Double) {
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return (linear(red), linear(green), linear(blue))
    }

    /// Relative luminance, WCAG 2.2.
    public var luminance: Double {
        let (red, green, blue) = linear
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    /// From 1 to 21. Text needs 4.5.
    public func contrast(with other: LineColor) -> Double {
        let (light, dark) = (max(luminance, other.luminance), min(luminance, other.luminance))
        return (light + 0.05) / (dark + 0.05)
    }

    /// The colour of text on this one: `wanted` when it can be read, else black or white. One of the two always reaches 4.5.
    public func readableText(_ wanted: LineColor?) -> LineColor {
        if let wanted, contrast(with: wanted) >= 4.5 { return wanted }
        return contrast(with: .white) >= 4.5 ? .white : .black
    }

    public static let white = LineColor(red: 255, green: 255, blue: 255)
    public static let black = LineColor(red: 0, green: 0, blue: 0)
}
