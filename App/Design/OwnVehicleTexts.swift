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
