import Domain
import SwiftUI

// The own vehicle in words: always "la tua bici", because "bici" alone could be a shared one.

nonisolated extension Mode {
    /// "Bicicletta", in a list of what the traveller can have.
    var ownKind: String {
        switch self {
        case .bicycle: String(localized: "Bicicletta")
        case .scooter: String(localized: "Monopattino")
        default: String(localized: "Auto")
        }
    }

    /// "la tua bici".
    var ownName: String {
        switch self {
        case .bicycle: String(localized: "la tua bici")
        case .scooter: String(localized: "il tuo monopattino")
        default: String(localized: "la tua auto")
        }
    }

    /// "la bici", where it is clear that it is their own.
    var ownShortName: String {
        switch self {
        case .bicycle: String(localized: "la bici")
        case .scooter: String(localized: "il monopattino")
        default: String(localized: "l'auto")
        }
    }

    fileprivate var fetchText: String {
        self == .scooter ? String(localized: "Passa a prenderlo") : String(localized: "Passa a prenderla")
    }
}

nonisolated extension Parking {
    /// The name of a place that has none.
    var kindText: String {
        switch kind {
        case .bicycles: String(localized: "Parcheggio bici")
        case .parkAndRide: String(localized: "Parcheggio di interscambio")
        case .carPark: String(localized: "Parcheggio pubblico vicino alla stazione")
        case .noneKnown: String(localized: "Nessun parcheggio bici noto")
        case nil: String(localized: "Parcheggio")
        }
    }

    /// Only what is known: nothing is said of the rest, which is not a no.
    var facts: [String] {
        [
            isCovered.map { $0 ? String(localized: "coperto") : String(localized: "non coperto") },
            isSupervised.map { $0 ? String(localized: "custodito") : String(localized: "non custodito") },
            hasFee.map { $0 ? String(localized: "a pagamento") : String(localized: "gratuito") },
            // All of them: how many are free nobody knows.
            capacity.map { String(localized: "\($0) posti in tutto") }, hours,
        ].compactMap(\.self)
    }

    /// "lun-sab 06:00-23:00". A word without a translation here stays as OpenStreetMap writes it.
    private var hours: String? {
        guard let openingHours else { return nil }
        if openingHours == "24/7" { return String(localized: "sempre aperto") }
        var calendar = Calendar.italy
        calendar.locale = .current
        let days = zip(["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"], calendar.shortWeekdaySymbols)
        let words = Dictionary(uniqueKeysWithValues: days)
            .merging(["PH": String(localized: "festivi"), "off": String(localized: "chiuso")]) { first, _ in first }
        return openingHours.replacing(/[A-Za-z]+/) { words[String($0.output)] ?? String($0.output) }
            .replacing(";", with: ",")
            // One that does not end a line.
            .replacing("-", with: "\u{2011}")
    }
}

nonisolated extension ParkedVehicle {
    /// "La tua bici è a Bici Park Mestre, dalle 08:12". Or "sarà", for who has said it before they set out.
    func text(at now: Date) -> String {
        let start = mode.ownName.asSentence
        let isThere = since.instant <= now
        let place =
            if let name {
                isThere ? String(localized: "\(start) è a \(name)") : String(localized: "\(start) sarà a \(name)")
            } else if let stop {
                isThere
                    ? String(localized: "\(start) è vicino a \(stop)") : String(localized: "\(start) sarà vicino a \(stop)")
            } else {
                String(localized: "\(start) non è con te")
            }
        return "\(place), \(moment(from: now))"
    }

    /// A vehicle can stand there for days: the day is what tells that it is not there any more.
    private func moment(from now: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = since.timeZone
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: since.instant), to: calendar.startOfDay(for: now)
        ).day
        return switch days {
        case 0: String(localized: "dalle \(since.clock)")
        case 1: String(localized: "da ieri alle \(since.clock)")
        case -1: String(localized: "da domani alle \(since.clock)")
        default: String(localized: "da \(since.date(from: now, withWeekday: true)) alle \(since.clock)")
        }
    }
}

/// Where the own vehicle is when it is not with the traveller, and the way to say that it is again, or to go by way of it.
struct AwayVehicleRow: View {
    let mode: Mode
    let text: String
    let canBeFetched: Bool
    let action: () -> Void

    var body: some View {
        PairLayout {
            Label(text, systemImage: mode.vehicleSymbol)
        } trailing: {
            Button(action: action) {
                Text(canBeFetched ? mode.fetchText : String(localized: "È con me")).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.borderless)
        }
        .listRowInsets(.vertical, 4)
    }
}
