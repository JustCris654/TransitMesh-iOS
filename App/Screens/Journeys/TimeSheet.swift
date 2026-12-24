import Domain
import SwiftUI

/// Wheels for a day and a time, over the page or next to their button. Nothing is searched until they are confirmed.
struct TimeSheet: View {
    let title: LocalizedStringKey
    @Binding var date: Date
    let choose: () -> Void
    @State private var wheels = Wheels.Reference()
    @State private var isConfirmed = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Wheels(date: $date, reference: wheels)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) { isConfirmed = true }
                    }
                }
                .task(id: isConfirmed) {
                    guard isConfirmed else { return }
                    // The traveller has seen where the wheel goes, and not that it still turns.
                    while wheels.picker?.isTurning == true, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
                    guard !Task.isCancelled else { return }
                    date = wheels.picker?.date ?? date
                    choose()
                    dismiss()
                }
        }
        .frame(minWidth: 320, minHeight: 280)
        .presentationDetents([.medium])
    }
}

/// Those of UIKit: a `DatePicker` has the time of a wheel only when it rests, and does not tell that it still turns.
private struct Wheels: UIViewRepresentable {
    final class Reference { weak var picker: UIDatePicker? }

    @Binding var date: Date
    let reference: Reference

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        reference.picker = picker
        picker.preferredDatePickerStyle = .wheels
        picker.timeZone = .italy
        // Within a year, so that a day needs no year.
        picker.minimumDate = .now
        picker.maximumDate = .now.addingTimeInterval(360 * 86400)
        picker.date = date
        picker.addAction(UIAction { date = ($0.sender as? UIDatePicker)?.date ?? date }, for: .valueChanged)
        return picker
    }

    func updateUIView(_: UIDatePicker, context: Context) {}
}

extension UIView {
    /// Whether something in it is moved by a finger, or goes on after it.
    fileprivate var isTurning: Bool {
        (self as? UIScrollView).map { $0.isTracking || $0.isDecelerating } == true || subviews.contains(where: \.isTurning)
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

    /// "lunedì 4 gennaio 2027".
    func day(from now: Date) -> String { ServiceTime(chosen: date).date(from: now, withWeekday: true) }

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
