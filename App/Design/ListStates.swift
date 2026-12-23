import Domain
import SwiftUI

// The states of every list: `LoadingRows`, `Notice` for an empty or failed one without rows,
// `FreshnessLine` for rows that are on the screen, with their age.

/// Rows with the final shape, without text. After a second they say what is coming.
struct LoadingRows: View {
    let text: LocalizedStringKey

    @State private var isSlow = false
    @ScaledMetric private var rowHeight = 62
    @ScaledMetric private var barHeight = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isSlow {
                Text(text).font(.subheadline).foregroundStyle(.quiet).padding(.vertical, 10)
            }
            ForEach(0..<5, id: \.self) { index in
                HStack(spacing: 14) {
                    bar.frame(width: 50, height: barHeight * 1.7)
                    bar.frame(maxWidth: index.isMultiple(of: 2) ? 170 : 120)
                    Spacer()
                    bar.frame(width: 56)
                }
                .frame(height: rowHeight)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .task {
            try? await Task.sleep(for: .seconds(1))
            isSlow = !Task.isCancelled
        }
    }

    private var bar: some View {
        RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.08)).frame(height: barHeight)
    }
}

/// Instead of the rows, when there are none: why, and what to do.
struct Notice: View {
    let title: String
    var detail: String?
    var symbol: String
    var actionTitle: LocalizedStringKey = "Riprova"
    var action: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.headline)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(.quiet) }
            if let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
    }
}

extension Notice {
    init(failure: BackendError, retry: @escaping () -> Void) {
        self.init(
            title: failure.title, detail: failure.detail, symbol: failure == .offline ? "wifi.slash" : "exclamationmark.circle",
            action: Refresh.pause(after: failure) == nil ? nil : retry)
    }
}

/// The age of the rows, and why they are old when an update failed.
struct FreshnessLine: View {
    let receivedAt: Date
    let failure: BackendError?
    let now: Date
    let retry: () -> Void

    var body: some View {
        if let failure {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    message(failure)
                    Spacer(minLength: 0)
                    retryButton
                }
                VStack(alignment: .leading, spacing: 0) {
                    message(failure)
                    retryButton
                }
            }
        } else {
            Text("Aggiornato \(Texts.age(of: receivedAt, now: now))")
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(.quiet)
        }
    }

    private func message(_ failure: BackendError) -> some View {
        let clock = ServiceTime(onPhone: receivedAt).clock
        return Label {
            Text(failure == .offline ? "Sei offline: orari delle \(clock)" : "Impossibile aggiornare: orari delle \(clock)")
        } icon: {
            Image(systemName: failure == .offline ? "wifi.slash" : "exclamationmark.circle")
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.late)
        .accessibilityElement(children: .combine)
    }

    private var retryButton: some View {
        Button("Riprova", action: retry).font(.subheadline.weight(.semibold)).frame(minHeight: 44)
    }
}

nonisolated extension BackendError {
    var title: String {
        switch self {
        case .offline: String(localized: "Sei offline")
        case .unreachable: String(localized: "Il server non risponde")
        case .starting: String(localized: "Il server si sta avviando")
        case .timetablesUnavailable: String(localized: "Gli orari non rispondono")
        case .outsideCoverage: String(localized: "Qui non abbiamo ancora orari")
        case .dateOutOfRange: String(localized: "Non ci sono orari per questo giorno")
        case .notFound: String(localized: "Non c'è più negli orari di oggi")
        case .unsupported: String(localized: "Questo server non lo sa fare")
        case .broken: String(localized: "Qualcosa non ha funzionato")
        }
    }

    var detail: String? {
        switch self {
        case .offline: String(localized: "Riprovo da solo quando torna la rete.")
        case .starting: String(localized: "Di solito bastano pochi secondi.")
        case .unreachable, .timetablesUnavailable: String(localized: "Non vuol dire che non ci siano corse.")
        case .outsideCoverage, .dateOutOfRange, .notFound, .unsupported, .broken: nil
        }
    }
}
