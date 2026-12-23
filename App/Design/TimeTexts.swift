import Domain
import Foundation

// The only place that writes times, durations, distances and ages.

nonisolated extension ServiceTime {
    /// A moment on the clock of the phone, such as when an answer arrived.
    init(onPhone instant: Date) {
        self.init(instant: instant, offset: TimeZone.current.secondsFromGMT(for: instant))
    }

    /// "09:05", as on the board of the stop.
    var clock: String {
        instant.formatted(
            Date.VerbatimFormatStyle(
                format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
                locale: .current, timeZone: timeZone, calendar: Calendar(identifier: .gregorian)))
    }

    /// "alle 9 e 5".
    var spokenClock: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let (hour, minute) = (calendar.component(.hour, from: instant), calendar.component(.minute, from: instant))
        let start =
            switch hour {
            case 0: String(localized: "a mezzanotte")
            case 1: String(localized: "all'una")
            default: String(localized: "alle \(hour)")
            }
        return minute == 0 ? start : String(localized: "\(start) e \(minute)")
    }

    /// Days between today and this moment, on the calendar of the stop.
    func daysAhead(of now: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: instant)).day
            ?? 0
    }

    /// "31 dicembre", with the year when it is not this one.
    func date(from now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let style = Date.FormatStyle(timeZone: timeZone).day().month(.wide)
        return instant.formatted(calendar.isDate(now, equalTo: instant, toGranularity: .year) ? style : style.year())
    }
}

nonisolated enum Texts {
    /// "8 min", "4 h 14 min".
    static func duration(_ duration: Duration) -> String {
        let minutes = Int((Double(duration.components.seconds) / 60).rounded())
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return String(localized: "\(rest) min") }
        return rest == 0 ? String(localized: "\(hours) h") : String(localized: "\(hours) h \(rest) min")
    }

    /// "80 m", "1,2 km".
    static func distance(_ metres: Double) -> String {
        Measurement(value: metres, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }

    /// "adesso", "40 s fa", "3 min fa". Seconds in tens: a number that runs asks for attention.
    static func age(of moment: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(moment))
        if seconds < 10 { return String(localized: "adesso") }
        if seconds < 60 { return String(localized: "\(seconds / 10 * 10) s fa") }
        if seconds < 3600 { return String(localized: "\(seconds / 60) min fa") }
        return String(localized: "alle \(ServiceTime(onPhone: moment).clock)")
    }
}
