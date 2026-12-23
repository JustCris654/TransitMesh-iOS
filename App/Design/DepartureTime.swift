import Domain
import SwiftUI

/// When a run leaves, in words: made once for each answer and each minute, not while drawing.
nonisolated struct DepartureTime: Hashable {
    enum Delay: Hashable {
        case onTime
        case late(Int)
        case early(Int)
        /// Live, without a timetable to compare with.
        case unknown

        var text: String {
            switch self {
            case .onTime: String(localized: "in orario")
            case .late(let minutes): String(localized: "+\(minutes) min")
            case .early(let minutes): String(localized: "−\(minutes) min")
            case .unknown: String(localized: "in tempo reale")
            }
        }

        var spoken: String {
            switch self {
            case .onTime: String(localized: "in orario, in tempo reale")
            case .late(let minutes): String(localized: "in ritardo di \(minutes) minuti")
            case .early(let minutes): String(localized: "in anticipo di \(minutes) minuti")
            case .unknown: String(localized: "in tempo reale")
            }
        }
    }

    /// "4 min", "ora", or the clock when it is far.
    var large: String
    /// The clock next to the minutes, or the day next to a clock.
    var small: String?
    /// Only for a live time.
    var delay: Delay?
    var isCanceled = false
    /// "tra 9 minuti, alle 10 e 28, in ritardo di 3 minuti".
    var spoken: String

    init(_ time: RunTime, state: RunState, now: Date) {
        let clock = time.best.clock
        let spokenClock = time.best.spokenClock
        guard state != .canceled else {
            large = clock
            isCanceled = true
            spoken = String(localized: "\(spokenClock), cancellata")
            return
        }
        // Rounded down: better early at the stop than late.
        let minutes = Int((time.best.instant.timeIntervalSince(now) / 60).rounded(.down))
        if minutes > 60 {
            large = clock
            switch time.best.daysAhead(of: now) {
            case ...0: spoken = spokenClock
            case 1:
                small = String(localized: "domani")
                spoken = String(localized: "domani \(spokenClock)")
            default:
                small = time.best.instant.formatted(Date.FormatStyle(timeZone: time.best.timeZone).weekday(.wide))
                spoken = "\(small ?? "") \(spokenClock)"
            }
        } else {
            small = clock
            large = minutes < 1 ? String(localized: "ora") : String(localized: "\(minutes) min")
            let wait = minutes < 1 ? String(localized: "ora") : String(localized: "tra \(minutes) minuti")
            spoken = "\(wait), \(spokenClock)"
        }
        if state.isLive {
            let delay = Delay(minutes: time.delayMinutes)
            self.delay = delay
            spoken += ", \(delay.spoken)"
        } else {
            spoken += ", " + String(localized: "da orario")
        }
    }
}

nonisolated extension DepartureTime.Delay {
    init(minutes: Int?) {
        self =
            switch minutes {
            case nil: .unknown
            case 0?: .onTime
            case let late? where late > 0: .late(late)
            case let early?: .early(-early)
            }
    }
}

struct DepartureTimeView: View {
    let time: DepartureTime
    var alignment: HorizontalAlignment = .trailing

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if time.delay != nil { LiveSymbol() }
                Text(time.large)
                    .font(.title3.weight(.semibold))
                    .strikethrough(time.isCanceled)
                    .foregroundStyle(time.isCanceled ? .quiet : .primary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let delay = time.delay { DelayText(delay: delay) }
                if let small = time.small { Text(small).foregroundStyle(.quiet) }
                if time.isCanceled { Text("Cancellata").fontWeight(.semibold).foregroundStyle(.canceled) }
            }
            .font(.footnote)
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// Next to every time that is predicted or measured, never next to one of the timetable.
struct LiveSymbol: View {
    var body: some View {
        Image(systemName: "dot.radiowaves.up.forward")
            .font(.caption.weight(.bold))
            .foregroundStyle(.live)
            .accessibilityLabel("In tempo reale")
    }
}

struct DelayText: View {
    let delay: DepartureTime.Delay

    var body: some View {
        Text(delay.text)
            .fontWeight(.medium)
            .foregroundStyle(isAsPlanned ? .live : .late)
    }

    /// An early run is a warning too: it can be missed.
    private var isAsPlanned: Bool {
        switch delay {
        case .onTime, .unknown: true
        case .late, .early: false
        }
    }
}
