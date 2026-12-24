import Domain
import SwiftUI

/// Another departure of a ride. A tap takes it in the place of the ride. When it breaks the connections, it looks for how to go on.
struct OtherDepartureRow: View {
    let other: Ride.Alternative
    /// The position of the ride in the journey.
    let ride: Int
    let journey: Journey
    let model: JourneyModel

    @Environment(Router.self) private var router

    var body: some View {
        Button {
            if other.keepsConnections {
                model.take(other, forRideAt: ride)
            } else {
                model.search(model.route(fromRideAt: ride, of: journey, toCatch: other), router)
            }
        } label: {
            PairLayout {
                VStack(alignment: .leading, spacing: 3) {
                    FlowLayout(spacing: 8) {
                        LineBadge(line: other.line)
                        if let day = other.departure.day(from: model.now) { Text(day).font(.footnote) }
                        Text(other.departure.clock).fontWeight(.semibold)
                        if let number = other.trainNumber { Text(number).font(.footnote) }
                    }
                    .monospacedDigit()
                    // A clock that is broken in two is read as another number.
                    .lineLimit(1)
                    Group {
                        if let place = place() { Text(place) }
                        Text(cost()).monospacedDigit()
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
                    Text(other.keepsConnections ? "Prendi" : "Cerca").foregroundStyle(.tint)
                }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityHint(other.keepsConnections ? "Cambia il viaggio" : "Cerca come continuare")
        .accessibilityInputLabels([other.keepsConnections ? "Prendi" : "Cerca"])
    }

    private var leg: Leg { journey.legs[ride] }

    /// What is not as in the ride: another direction, that the spoken name has already, another stop.
    private func place(isSpoken: Bool = false) -> String? {
        let parts = [
            isSpoken || other.headsign == leg.ride?.headsign ? nil : other.direction,
            other.from.name == leg.from.name ? nil : String(localized: "da \(other.from.name)"),
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// "Perdi la coincidenza, arrivi alle 11:49, 14 min dopo".
    private func cost(isSpoken: Bool = false) -> String {
        let isLast = journey.legs[(ride + 1)...].allSatisfy { $0.ride == nil }
        var parts = other.keepsConnections || isLast ? [] : [String(localized: "perdi la coincidenza")]
        if let arrival = journey.arrival(with: other, insteadOfRideAt: ride) {
            let moment = arrival.moment(from: model.now, after: other.departure, isSpoken: isSpoken)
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
            other.name, other.departure.moment(from: model.now, isSpoken: true), place(isSpoken: true), cost(isSpoken: true),
            failure,
        ].compactMap(\.self).joined(separator: ", ")
    }
}

/// In the place of other departures: that there is none, once the server has said so.
struct NoOtherDeparture: View {
    let model: JourneyModel

    var body: some View {
        Group {
            if model.knowsOthers {
                Text("Nessun'altra partenza conosciuta")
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
