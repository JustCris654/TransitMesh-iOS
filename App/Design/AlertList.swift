import Domain
import SwiftUI

/// The alerts of a page in one row, however many they are: the times come first. A tap opens them.
struct AlertRows: View {
    let alerts: [Domain.Alert]

    @State private var isOpen = false

    var body: some View {
        if alerts.count == 1 {
            AlertRow(alert: alerts[0]).rowGround(.attention)
        } else if let first = alerts.first {
            DisclosureGroup(isExpanded: $isOpen) {
                ForEach(alerts) { AlertRow(alert: $0) }
            } label: {
                AlertLabel(
                    title: String(localized: "\(alerts.count) avvisi"), detail: isOpen ? nil : first.title, isOpen: isOpen,
                    spoken: String(localized: "\(alerts.count) avvisi: \(first.title)"))
            }
            .rowGround(.attention)
        }
    }
}

private struct AlertRow: View {
    let alert: Domain.Alert

    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(alignment: .leading, spacing: 8) {
                if !alert.details.isEmpty { Text(alert.details).textSelection(.enabled) }
                if let period = alert.period { Text(period) }
                if let url = alert.url {
                    // Else a tap on the text over it opens it too.
                    Link("Leggi sul sito dell'operatore", destination: url).asLink().buttonStyle(.borderless)
                        .frame(minHeight: 44)
                }
            }
            .font(.detail)
        } label: {
            AlertLabel(title: alert.title, isOpen: isOpen, spoken: String(localized: "Avviso: \(alert.title)"))
        }
    }
}

private struct AlertLabel: View {
    let title: String
    var detail: String?
    let isOpen: Bool
    let spoken: String

    var body: some View {
        AttentionLabel(symbol: "exclamationmark.triangle.fill") {
            Text(title).font(.row, weight: .semibold).lineLimit(isOpen ? nil : 1)
            if let detail { Text(detail).font(.detail).lineLimit(1) }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

nonisolated extension Domain.Alert {
    var title: String {
        if !header.isEmpty { return header }
        return switch effect {
        case .noService: String(localized: "Servizio sospeso")
        case .reducedService: String(localized: "Servizio ridotto")
        case .significantDelays: String(localized: "Forti ritardi")
        case .detour: String(localized: "Percorso deviato")
        case .additionalService: String(localized: "Corse in più")
        case .modifiedService: String(localized: "Servizio modificato")
        case .stopMoved: String(localized: "Fermata spostata")
        case .other: String(localized: "Avviso dell'operatore")
        }
    }

    /// Many feeds write the same text twice.
    fileprivate var details: String {
        description == header ? "" : description
    }

    fileprivate var period: String? {
        guard let endsAt else { return nil }
        return String(localized: "Fine: \(endsAt.date(from: .now)), \(endsAt.clock)")
    }
}
