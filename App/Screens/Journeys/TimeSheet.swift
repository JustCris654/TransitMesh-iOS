import Domain
import SwiftUI

/// Wheels for a day and a time, over the page. Nothing is searched until they are confirmed.
struct TimeSheet: View {
    let title: LocalizedStringKey
    @Binding var date: Date
    let choose: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            // Within a year, so that a day needs no year.
            DatePicker(title, selection: $date, in: .now ... .now.addingTimeInterval(360 * 86400))
                .datePickerStyle(.wheel)
                .labelsHidden()
                .environment(\.timeZone, .italy)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) {
                            choose()
                            dismiss()
                        }
                    }
                }
        }
        .frame(minWidth: 320, minHeight: 280)
        .presentationDetents([.medium])
        .presentationCompactAdaptation(.sheet)
    }
}

extension TimeZone {
    /// Of all the stops: a time is chosen on their clock, wherever the phone is.
    nonisolated static let italy = TimeZone(identifier: "Europe/Rome") ?? .current
}

extension Calendar {
    /// For the days of a search.
    nonisolated static let italy = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .italy
        return calendar
    }()
}

nonisolated extension ServiceTime {
    /// A time that the traveller has chosen, or a limit of a search: no stop gives its offset.
    init(chosen date: Date) {
        self.init(instant: date, offset: TimeZone.italy.secondsFromGMT(for: date))
    }
}

nonisolated extension JourneyRequest.Time {
    var isDeparture: Bool { if case .departure = self { true } else { false } }
    var isArrival: Bool { if case .arrival = self { true } else { false } }

    var date: Date {
        switch self {
        case .now: .now
        case .departure(let date), .arrival(let date): date
        }
    }

    /// The same clock on the first of `days`, `YYYY-MM-DD`, or on the last one: on the nearer. `nil` on a day between them.
    func moved(into days: ClosedRange<String>) -> JourneyRequest.Time? {
        let style = Date.ISO8601FormatStyle(timeZone: .italy).year().month().day()
        let (day, calendar) = (date.formatted(style), Calendar.italy)
        guard !days.contains(day), let nearest = try? style.parse(day < days.lowerBound ? days.lowerBound : days.upperBound),
            let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: nearest).day,
            let moved = calendar.date(byAdding: .day, value: distance, to: date)
        else { return nil }
        return isArrival ? .arrival(moved) : .departure(moved)
    }

    /// "Parti ora", "Parti alle 08:30", "Arriva domani entro le 08:30".
    func text(from now: Date) -> String {
        switch self {
        case .now: return String(localized: "Parti ora")
        case .departure(let date):
            let time = ServiceTime(chosen: date)
            guard let day = time.day(from: now) else { return String(localized: "Parti alle \(time.clock)") }
            return String(localized: "Parti \(day) alle \(time.clock)")
        case .arrival(let date):
            let time = ServiceTime(chosen: date)
            guard let day = time.day(from: now) else { return String(localized: "Arriva entro le \(time.clock)") }
            return String(localized: "Arriva \(day) entro le \(time.clock)")
        }
    }
}
