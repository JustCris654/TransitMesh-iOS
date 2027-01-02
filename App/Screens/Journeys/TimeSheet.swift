import Domain
import SwiftUI

/// A time or a minimum stay over the page, or next to its button on iPad. Only a confirmation starts a search.
struct TimeSheet: View {
    let model: JourneysModel
    let choice: JourneysModel.Sheet
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var size
    @State private var wheels = Wheels.Reference()
    @State private var isConfirmed = false
    @State private var chosen: Route?
    @Environment(\.dismiss) private var dismiss

    private var title: LocalizedStringKey {
        if choice == .stay { return "Andata e ritorno" }
        return choice == .arrival ? "Arriva entro" : "Parti alle"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if choice == .stay {
                    Text("Quanto vuoi restare a destinazione?").font(.direction)
                }
                Wheels(model: model, isStay: choice == .stay, reference: wheels)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if choice == .stay {
                    Text("Indica il tempo minimo. I tratti a piedi da e verso la fermata non contano.")
                        .font(.detail).padding(.horizontal)
                    if model.route.minimumStay != nil {
                        Button("Solo andata") {
                            chosen = model.oneWay
                            dismiss()
                        }
                        .font(.row, weight: .semibold).frame(minHeight: 44)
                    }
                }
            }
            .padding(.vertical, choice == .stay ? 8 : 0)
            .multilineTextAlignment(.center)
            .containerBackground(.panel, for: .navigation)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { isConfirmed = true }
                        .disabled(choice == .stay && model.draftStay == 0)
                }
            }
            .task(id: isConfirmed) {
                guard isConfirmed else { return }
                // A flick immediately followed by a tap still chooses what the wheel rolls to.
                while wheels.picker?.isTurning == true, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
                guard !Task.isCancelled else { return }
                var route = model.route
                if choice == .stay {
                    let seconds = wheels.picker?.countDownDuration ?? model.draftStay
                    guard seconds > 0 else {
                        isConfirmed = false
                        return
                    }
                    route.minimumStay = Int(seconds / 60)
                } else {
                    let date = max(wheels.picker?.date ?? model.draft, .now)
                    route.time = choice == .arrival ? .arrival(date) : .departure(date)
                }
                chosen = route
                dismiss()
            }
        }
        .frame(minWidth: 320, minHeight: choice == .stay ? 360 : 280)
        .presentationDetents(detents)
        .onDisappear { if let chosen { router.show(chosen) } }
    }

    private var detents: Set<PresentationDetent> {
        guard choice == .stay else { return [.medium] }
        return size.isAccessibilitySize ? [.large] : [.medium, .large]
    }
}

/// A SwiftUI DatePicker reports a value only when a wheel rests and cannot say whether it is still moving.
private struct Wheels: UIViewRepresentable {
    final class Reference { weak var picker: UIDatePicker? }

    let model: JourneysModel
    let isStay: Bool
    let reference: Reference

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        reference.picker = picker
        picker.preferredDatePickerStyle = .wheels
        if isStay {
            picker.datePickerMode = .countDownTimer
            picker.minuteInterval = 5
            picker.countDownDuration = model.draftStay
        } else {
            picker.timeZone = .italy
            // Within a year, so that a day needs no year.
            picker.minimumDate = .now
            picker.maximumDate = .now.addingTimeInterval(360 * 86400)
            picker.date = model.draft
        }
        picker.addAction(
            UIAction { action in
                guard let picker = action.sender as? UIDatePicker else { return }
                if isStay { model.draftStay = picker.countDownDuration } else { model.draft = picker.date }
            }, for: .valueChanged)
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

extension Calendar {
    /// For the days of a search.
    nonisolated static let italy = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .italy
        return calendar
    }()
}

nonisolated extension ServiceTime {
    /// A time that no stop provides an offset for: chosen by the traveller, the limit of a search, or when guidance opens.
    init(chosen date: Date) {
        self.init(instant: date, offset: TimeZone.italy.secondsFromGMT(for: date))
    }
}

nonisolated extension JourneyRequest.Time {
    var isDeparture: Bool { if case .departure = self { true } else { false } }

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
