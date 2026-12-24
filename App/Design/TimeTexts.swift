import Domain
import Foundation

// The only place that writes times, durations, distances and ages.

nonisolated extension ServiceTime {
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

    /// "domani", "venerdì", "15 gen", on the calendar of the stop. `nil` for a time of today or gone.
    func day(from now: Date) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: instant)).day
        return switch days ?? 0 {
        case ...0: nil
        case 1: String(localized: "domani")
        case ...6: instant.formatted(Date.FormatStyle(timeZone: timeZone).weekday(.wide))
        default: instant.formatted(Date.FormatStyle(timeZone: timeZone).day().month(.abbreviated))
        }
    }

    /// The same for a time next to `other`, which has already said its own day.
    func day(from now: Date, after other: ServiceTime) -> String? {
        let own = day(from: now)
        return own == other.day(from: now) ? nil : own
    }

    /// "alle 09:05", "domani alle 09:05", for a sentence. `other`: a time that comes before it there.
    func moment(from now: Date, after other: ServiceTime? = nil, isSpoken: Bool = false) -> String {
        let day = other.map { self.day(from: now, after: $0) } ?? self.day(from: now)
        return [day, isSpoken ? spokenClock : String(localized: "alle \(clock)")].compactMap(\.self).joined(separator: " ")
    }

    /// "31 dicembre", with the year when it is not this one. The day of the week is for a sentence: "fino a venerdì 8
    /// gennaio", because the article before a number changes ("al 7", "all'8").
    func date(from now: Date, withWeekday: Bool = false) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let date = Date.FormatStyle(timeZone: timeZone).day().month(.wide)
        let style = withWeekday ? date.weekday(.wide) : date
        return instant.formatted(calendar.isDate(now, equalTo: instant, toGranularity: .year) ? style : style.year())
    }
}

nonisolated extension String {
    /// With a capital at its start.
    var asSentence: String { prefix(1).uppercased() + dropFirst() }
}

nonisolated enum Texts {
    /// "8 min", "4 h 14 min".
    static func duration(_ duration: Duration) -> String {
        let minutes = Int((Double(duration.components.seconds) / 60).rounded())
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return String(localized: "\(rest) min") }
        return rest == 0 ? String(localized: "\(hours) h") : String(localized: "\(hours) h \(rest) min")
    }

    /// "4 ore e 14 minuti".
    static func spokenDuration(minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }

    /// "80 m", "1,2 km".
    static func distance(_ metres: Double) -> String { distance(metres, isSpoken: false) }

    /// "80 metri" for VoiceOver.
    static func distance(_ metres: Double, isSpoken: Bool) -> String {
        // From 900 metres the system writes "0,95 km".
        Measurement<UnitLength>(value: 900..<1000 ~= metres ? 1000 : metres, unit: .meters)
            .formatted(.measurement(width: isSpoken ? .wide : .abbreviated, usage: .road))
    }

    /// "a 80 metri".
    static func spokenDistance(_ metres: Double) -> String { String(localized: "a \(distance(metres, isSpoken: true))") }

    /// "adesso", "40 s fa", "3 min fa", "2 h fa", and "2 ore fa" for VoiceOver, which reads the letters of the others.
    /// Never a clock: the one of the phone can be another than that of the stop. Seconds in tens: a number that runs asks
    /// for attention.
    static func age(of moment: Date, now: Date, isSpoken: Bool = false) -> String {
        let seconds = Int(now.timeIntervalSince(moment))
        if seconds < 10 { return String(localized: "adesso") }
        let age = Duration.seconds(seconds < 60 ? seconds / 10 * 10 : seconds).formatted(
            .units(
                allowed: [.hours, .minutes, .seconds], width: isSpoken ? .wide : .abbreviated, maximumUnitCount: 1,
                fractionalPart: .hide(rounded: .down)))
        return String(localized: "\(age) fa")
    }
}
