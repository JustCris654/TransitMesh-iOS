import Domain
import SwiftUI

// What the operators of shared vehicles tell, in the card of a vehicle and in a journey.

nonisolated extension Rental {
    /// "Bici elettrica condivisa".
    var kind: String {
        isMotorized && mode == .bicycle ? String(localized: "Bici elettrica condivisa") : mode.sharedName
    }

    /// "33 km".
    var rangeText: String? { range.map { Texts.distance(Double($0)) } }

    /// "Autonomia: 33 km": alone the number would be read as how far away the vehicle is.
    var rangeSentence: String? { rangeText.map { String(localized: "Autonomia: \($0)") } }
}

nonisolated extension SharingStation {
    /// "8 posti liberi". `nil` when the operator does not say.
    var docks: String? {
        guard isReturning else { return String(localized: "Ora non accetta riconsegne") }
        return freeDocks.map { $0 == 0 ? String(localized: "Nessun posto libero") : String(localized: "\($0) posti liberi") }
    }
}

nonisolated extension Mode {
    /// "3 monopattini".
    func shared(_ count: Int) -> String {
        switch self {
        case .bicycle: String(localized: "\(count) bici")
        case .scooter: String(localized: "\(count) monopattini")
        case .moped: String(localized: "\(count) scooter")
        default: String(localized: "\(count) auto")
        }
    }
}

nonisolated extension SharedSpot {
    /// "15 bici, 8 posti liberi", for one station.
    var facts: [String] {
        let available = available.map { $0.mode.shared($0.count) }
        let isClosed = !stations.isEmpty && stations.allSatisfy { !$0.isRenting }
        return (isClosed ? [String(localized: "Ora non si può noleggiare")] : available.isEmpty ? [Self.nothing] : available)
            + (count == 1 ? [stations.first?.docks].compactMap(\.self) : [])
    }

    private static var nothing: String { String(localized: "Nessun mezzo disponibile") }

    /// For VoiceOver, on the map.
    var spoken: String {
        let rental = count == 1 ? vehicles.first?.rental : nil
        let kind = count == 1 ? String(localized: "stazione di mezzi condivisi") : nil
        let parts = rental.map { [$0.kind, $0.systemName, $0.rangeSentence] } ?? [name, kind] + facts
        return parts.compactMap(\.self).joined(separator: ", ")
    }

    var name: String {
        if count == 1, let station = stations.first { return station.name }
        if count == 1, let vehicle = vehicles.first { return vehicle.rental.kind }
        return String(localized: "Mezzi condivisi")
    }
}

/// Opens a vehicle, or the site of who rents it.
struct OperatorButton: View {
    let name: String
    /// Of the vehicle. It can be one that only the app of the operator knows.
    let link: URL?
    let site: URL?

    @Environment(\.openURL) private var openURL
    @State private var isAppMissing = false

    var body: some View {
        if let first = link ?? site {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    open(first)
                } label: {
                    Label("Apri in \(name)", systemImage: "arrow.up.forward.app")
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.borderless)
                if isAppMissing { Text("Serve l'app di \(name)").font(.detail) }
            }
        }
    }

    private func open(_ link: URL) {
        openURL(link) { isOpen in
            guard !isOpen else { return }
            if let site, site != link { openURL(site) } else { isAppMissing = true }
        }
    }
}
