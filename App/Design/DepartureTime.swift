import Domain
import SwiftUI

/// What the real-time data say of a time. A time of the timetable has none.
nonisolated struct Delay: Hashable {
    /// Negative when early, `nil` without a timetable to compare with.
    var minutes: Int?
    /// Nobody has confirmed the prediction for a while: still the best that we know, but no longer live.
    var isOld: Bool

    /// `seenAt`: when the answer with this time arrived.
    init?(_ time: RunTime, state: RunState, seenAt: Date, now: Date) {
        guard state.isLive else { return nil }
        minutes = time.delayMinutes
        isOld = now.timeIntervalSince(seenAt) > Refresh.liveLimit
    }

    /// "+3 min", "era +3 min".
    var text: String {
        let text =
            switch minutes {
            case nil: String(localized: "in tempo reale")
            case 0?: String(localized: "in orario")
            case let late? where late > 0: String(localized: "+\(late) min")
            case let early?: String(localized: "−\(-early) min")
            }
        return isOld ? String(localized: "era \(text)") : text
    }

    var spoken: String {
        let text =
            switch minutes {
            case nil: String(localized: "in tempo reale")
            case 0?: isOld ? String(localized: "in orario") : String(localized: "in orario, in tempo reale")
            case let late? where late > 0: String(localized: "in ritardo di \(late) minuti")
            case let early?: String(localized: "in anticipo di \(-early) minuti")
            }
        return isOld ? String(localized: "era \(text)") : text
    }
}

/// When a run leaves, in words.
nonisolated struct DepartureTime: Hashable {
    /// To its departure. `nil` for "ora" and for a clock.
    var minutes: Int?
    /// "4 min", "ora", or the clock when it is far.
    var large: String
    /// The clock next to the minutes, or the day next to a clock.
    var small: String?
    /// Only for a predicted time.
    var delay: Delay?
    var isCanceled = false
    /// "tra 9 minuti, alle 10 e 28, in ritardo di 3 minuti".
    var spoken: String

    init(_ time: RunTime, state: RunState, seenAt: Date, now: Date) {
        let clock = time.best.clock
        let day = time.best.day(from: now)
        // Rounded down: better early at the stop than late.
        let minutes = Int((time.best.instant.timeIntervalSince(now) / 60).rounded(.down))
        if state == .canceled || minutes > 60 {
            large = clock
            small = day
            spoken = [day, time.best.spokenClock].compactMap(\.self).joined(separator: " ")
        } else {
            self.minutes = minutes < 1 ? nil : minutes
            large = minutes < 1 ? String(localized: "ora") : String(localized: "\(minutes) min")
            small = clock
            let wait = minutes < 1 ? String(localized: "ora") : String(localized: "tra \(minutes) minuti")
            spoken = "\(wait), \(time.best.spokenClock)"
        }
        if state == .canceled {
            isCanceled = true
            spoken = String(localized: "\(spoken), cancellata")
        } else {
            delay = Delay(time, state: state, seenAt: seenAt, now: now)
            spoken += ", " + (delay?.spoken ?? String(localized: "da orario"))
        }
    }
}

struct DepartureTimeView: View {
    let time: DepartureTime
    var alignment: HorizontalAlignment = .trailing

    @Environment(\.typeface) private var typeface

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            large.strikethrough(time.isCanceled)
            // One under the other when the text is so large that they do not fit.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 5) { details }
                VStack(alignment: alignment, spacing: 1) { details }
            }
        }
        .lineLimit(1)
    }

    /// The unit is smaller than its number.
    private var large: Text {
        guard let minutes = time.minutes else { return Text(time.large).font(typeface[.minutes]) }
        let number = Text(minutes, format: .number).font(typeface[.minutes])
        return Text("\(number) min").font(typeface[.minutesUnit])
    }

    @ViewBuilder private var details: some View {
        if let delay = time.delay { DelayText(delay: delay, hasSymbol: true) }
        if let small = time.small { Text(small).font(.detail) }
        if time.isCanceled { Text("Cancellata").inLabel(.canceled) }
    }
}

/// Next to every time that is predicted or measured, never next to one of the timetable or to an old prediction. It has the
/// colour of the text around it: green would also mean a green line.
struct LiveSymbol: View {
    var body: some View {
        Image(systemName: "dot.radiowaves.up.forward")
            .font(.caption.weight(.bold))
            .accessibilityLabel("In tempo reale")
    }
}

struct DelayText: View {
    let delay: Delay
    /// Where its time has no symbol of its own.
    var hasSymbol = false

    var body: some View {
        // An early run is a warning too: it can be missed. The colour is only for what is live.
        if !delay.isOld, let minutes = delay.minutes, minutes != 0 {
            text.inLabel(.late)
        } else {
            text.font(.detail, weight: delay.isOld ? .regular : .semibold)
        }
    }

    private var text: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if hasSymbol, !delay.isOld { LiveSymbol() }
            Text(delay.text)
        }
    }
}
