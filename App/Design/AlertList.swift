import Domain
import SwiftUI

/// The alerts of a page in one line, however many they are: the times come first. A tap opens them.
struct AlertList: View {
    let alerts: [Domain.Alert]

    var body: some View {
        if alerts.count == 1 {
            AlertRow(alert: alerts[0])
        } else if let first = alerts.first {
            let title = String(localized: "\(alerts.count) avvisi: \(first.title)")
            OpeningLine(title: title, openTitle: String(localized: "\(alerts.count) avvisi"), spoken: title) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(alerts) { AlertRow(alert: $0) }
                }
                .padding(.leading, 12)
            }
        }
    }
}

private struct AlertRow: View {
    let alert: Domain.Alert

    var body: some View {
        OpeningLine(title: alert.title, spoken: String(localized: "Avviso: \(alert.title)")) {
            VStack(alignment: .leading, spacing: 6) {
                if !alert.details.isEmpty { Text(alert.details).textSelection(.enabled) }
                if let period = alert.period { Text(period).foregroundStyle(.quiet) }
                if let url = alert.url {
                    Link("Leggi sul sito dell'operatore", destination: url).frame(minHeight: 44)
                }
            }
            .font(.subheadline)
            .padding(.bottom, 10)
        }
    }
}

/// One line of text that opens over more.
private struct OpeningLine<Content: View>: View {
    let title: String
    /// When the open text would repeat the title.
    var openTitle: String?
    let spoken: String
    @ViewBuilder let content: Content

    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reducesMotion ? nil : .snappy) { isOpen.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.late)
                    Text(isOpen ? openTitle ?? title : title)
                        .fontWeight(.medium)
                        .lineLimit(isOpen ? nil : 1)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.quiet)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .font(.subheadline)
                .frame(minHeight: 44)
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityValue(isOpen ? "aperto" : "chiuso")
            }
            .buttonStyle(.row)

            if isOpen { content.frame(maxWidth: .infinity, alignment: .leading) }
        }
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
        let day = Date.FormatStyle(timeZone: endsAt.timeZone).day().month(.wide)
        return String(localized: "Fine: \(endsAt.instant.formatted(day)), \(endsAt.clock)")
    }
}
