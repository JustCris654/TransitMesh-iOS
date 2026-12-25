import Domain
import SwiftUI

/// Another departure of a ride. A tap takes it in the place of the ride. When it breaks the connections, or the
/// way to it is not known, it looks for how to go on.
struct OtherDepartureRow: View {
    let other: Ride.Alternative
    /// The position of the ride in the journey.
    let ride: Int
    let journey: Journey
    let model: JourneyModel
    /// Over it, where nothing else says of whom it is.
    var title: String?

    @Environment(Router.self) private var router
    @Environment(\.accessibilityShowButtonShapes) private var showsButtonShapes

    var body: some View {
        Button {
            if canTake {
                model.take(other, forRideAt: ride)
            } else {
                model.search(model.route(fromRideAt: ride, of: journey, toCatch: other), router)
            }
        } label: {
            PairLayout {
                VStack(alignment: .leading, spacing: 3) {
                    if let title { Text(title).font(.footnote) }
                    FlowLayout(spacing: 8) {
                        LineBadge(line: other.line)
                        if let day = other.departure.best.day(from: model.now) { Text(day).font(.footnote) }
                        StopTime(
                            clock: other.departure.best.clock, delay: delay, isLive: delay?.isOld == false, isBold: true,
                            isCanceled: false)
                        if let number = other.trainNumber { Text(number).font(.footnote) }
                    }
                    .monospacedDigit()
                    // A clock that is broken in two is read as another number.
                    .lineLimit(1)
                    Group {
                        if let direction = other.direction, other.headsign != leg.ride?.headsign { Text(direction) }
                        if let start = other.start(insteadOf: leg) { Text(start).fontWeight(.semibold) }
                        let cost = cost()
                        if !cost.isEmpty { Text(cost).monospacedDigit() }
                        if case .failed(other.run, let failure) = model.choice {
                            Text(failure.title).foregroundStyle(.canceled)
                        }
                    }
                    .font(.footnote)
                }
                .foregroundStyle(Color.primary)
                .multilineTextAlignment(.leading)
            } trailing: {
                if case .coming(let coming, _) = model.choice, coming.run == other.run {
                    ProgressView()
                } else {
                    // The whole row is the button, and the system does not know that only this looks like one.
                    Text(canTake ? "Prendi" : "Cerca").foregroundStyle(.tint).underline(showsButtonShapes)
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityHint(canTake ? "Cambia il viaggio" : "Cerca come continuare")
        .accessibilityInputLabels([canTake ? "Prendi" : "Cerca"])
    }

    private var leg: Leg { journey.legs[ride] }
    private var canTake: Bool { journey.canTake(other, forRideAt: ride) }
    private var delay: Delay? { other.delay(at: model.now) }

    /// "Perdi la coincidenza, arrivi alle 11:49, 14 min dopo".
    private func cost(isSpoken: Bool = false) -> String {
        let isLast = journey.legs[(ride + 1)...].allSatisfy { $0.ride == nil }
        var parts = other.keepsConnections || isLast ? [] : [String(localized: "perdi la coincidenza")]
        if let arrival = journey.arrival(with: other, insteadOfRideAt: ride) {
            let moment = arrival.moment(from: model.now, after: other.departure.best, isSpoken: isSpoken)
            parts.append(String(localized: "arrivi \(moment)"))
            // Without an arrival of the journey there is nothing to compare it with.
            let later = journey.arrival.map { arrival.minutes(from: $0) } ?? 0
            let minutes =
                isSpoken ? Texts.spokenDuration(minutes: abs(later)) : Texts.duration(.seconds(abs(later) * 60))
            if later != 0 {
                parts.append(later > 0 ? String(localized: "\(minutes) dopo") : String(localized: "\(minutes) prima"))
            }
        }
        let text = parts.joined(separator: ", ")
        return isSpoken ? text : text.prefix(1).uppercased() + text.dropFirst()
    }

    private var spoken: String {
        var failure: String?
        if case .failed(other.run, let reason) = model.choice { failure = reason.title }
        return [
            title, other.name, other.departure.best.moment(from: model.now, isSpoken: true),
            delay?.spoken ?? String(localized: "da orario"), other.start(insteadOf: leg), cost(isSpoken: true), failure,
        ].compactMap(\.self).joined(separator: ", ")
    }
}

extension OtherDepartureRow {
    // The backend looks no further. Who does not know it takes the next of the operator for the next that there is.

    /// Over the first of them.
    static var scope: String { String(localized: "Solo dello stesso operatore") }
    /// Of the button that opens them, for VoiceOver.
    static func heading(of line: Line) -> String {
        String(localized: "Altre partenze dello stesso operatore, \(line.spokenName)")
    }
}

/// Under the other departures, which are only those of one operator: a search knows them all.
struct AllOperatorsRow: View {
    /// The position of the ride in the journey.
    let ride: Int
    let journey: Journey
    let model: JourneyModel

    @Environment(Router.self) private var router
    @Environment(\.accessibilityShowButtonShapes) private var showsButtonShapes

    var body: some View {
        Button {
            model.search(model.route(insteadOfRideAt: ride, of: journey), router)
        } label: {
            PairLayout {
                Text("Tutti gli operatori")
            } trailing: {
                Text("Cerca").foregroundStyle(.tint).underline(showsButtonShapes)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Cerca tra tutti gli operatori")
        .accessibilityInputLabels(["Cerca"])
    }
}

/// In the place of other departures: that there is none, once the server has said so.
struct NoOtherDeparture: View {
    let model: JourneyModel

    var body: some View {
        Group {
            if model.knowsOthers {
                Text("Nessun'altra partenza dello stesso operatore")
            } else if let failure = model.failure {
                Text(failure.title)
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Cerco altre partenze")
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.footnote)
    }
}
