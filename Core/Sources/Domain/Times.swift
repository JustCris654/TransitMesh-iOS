import Foundation

/// A moment, with the clock of the place where it happens.
///
/// The instant serves to sort and to count the minutes left. The offset serves to
/// write the time as the board of the stop does, wherever the phone thinks it is.
public struct ServiceTime: Hashable, Codable, Sendable, Comparable {
    /// Who moves it can get over the hour when the clocks change.
    public var instant: Date {
        didSet { if instant != oldValue { offset = TimeZone.italy.secondsFromGMT(for: instant) } }
    }
    /// Seconds from UTC at the stop.
    public var offset: Int

    public init(instant: Date, offset: Int) {
        self.instant = instant
        self.offset = offset
    }

    public var timeZone: TimeZone {
        TimeZone(secondsFromGMT: offset) ?? .gmt
    }

    public static func < (left: ServiceTime, right: ServiceTime) -> Bool {
        // The offset only settles the order of two clocks at one instant: without it they would be neither equal nor
        // in an order, and a sorted list could change at each refresh.
        (left.instant, left.offset) < (right.instant, right.offset)
    }

    /// Whole minutes between the two times as they are written, so that from 08:12 to 08:16 it is always 4.
    public func minutes(from earlier: ServiceTime) -> Int {
        func minute(_ time: ServiceTime) -> Int { Int((time.instant.timeIntervalSince1970 / 60).rounded(.down)) }
        return minute(self) - minute(earlier)
    }
}

extension TimeZone {
    /// Of all the stops: a time is chosen on their clock, wherever the phone is.
    public static let italy = TimeZone(identifier: "Europe/Rome") ?? .current
}

public enum RunState: String, Codable, Sendable {
    /// No real-time data: the times are those of the timetable.
    case timetable
    /// The times are predicted or measured.
    case live
    /// The run does not take place, or skips this stop.
    case canceled
    /// Not in the timetable.
    case added

    public var isLive: Bool { self == .live || self == .added }

    /// How long predicted times are worth more than the timetable after the last answer that had them. Operators take a
    /// run out of their real-time data for a minute or two, mostly around its departure.
    public static let liveLimit: TimeInterval = 120
}

/// The best known time, next to the one of the timetable.
public struct RunTime: Hashable, Codable, Sendable {
    public var best: ServiceTime
    /// `nil` when it is not known, as for an added run.
    public var scheduled: ServiceTime?

    public init(best: ServiceTime, scheduled: ServiceTime? = nil) {
        self.best = best
        self.scheduled = scheduled
    }

    /// Negative when early.
    public var delayMinutes: Int? { scheduled.map(best.minutes) }
}
