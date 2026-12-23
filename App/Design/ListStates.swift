import Domain
import SwiftUI

// The states of every list, as rows of a `List`: `LoadingRows`, `Notice` for an empty or failed one without rows,
// `FailureRow` over old rows, `AgeText` under fresh ones.

/// Rows with the final shape, without text. After a second they say what is coming.
struct LoadingRows: View {
    let text: LocalizedStringKey

    @State private var isSlow = false

    var body: some View {
        Section {
            ForEach(0..<5, id: \.self) { index in
                HStack {
                    Text(verbatim: "0000")
                    Text(verbatim: index.isMultiple(of: 2) ? "Una direzione lunga" : "Una direzione")
                    Spacer()
                    Text(verbatim: "00 min")
                }
                .padding(.vertical, 10)
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
            }
        } header: {
            if isSlow { Text(text) }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            isSlow = !Task.isCancelled
        }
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
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let detail { Text(detail) }
        } actions: {
            if let action { Button(actionTitle, action: action).buttonStyle(.bordered).controlSize(.large) }
        }
    }
}

extension Notice {
    init(failure: BackendError, retry: @escaping () -> Void) {
        self.init(
            title: failure.title, detail: failure.detail, symbol: failure == .offline ? "wifi.slash" : "exclamationmark.circle",
            action: Refresh.pause(after: failure) == nil ? nil : retry)
    }
}

/// Over rows that an update could not replace: why they are old, and how old.
struct FailureRow: View {
    let failure: BackendError
    let receivedAt: Date
    let retry: () -> Void

    var body: some View {
        let clock = ServiceTime(onPhone: receivedAt).clock
        HStack {
            Label {
                Text(failure == .offline ? "Sei offline" : "Impossibile aggiornare")
                Text("Orari delle \(clock)")
            } icon: {
                Image(systemName: failure == .offline ? "wifi.slash" : "exclamationmark.circle").foregroundStyle(.late)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button(action: retry) { Text("Riprova").frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.borderless)
        }
    }
}

/// Under fresh rows.
struct AgeText: View {
    let receivedAt: Date
    let now: Date

    var body: some View {
        Text("Aggiornato \(Texts.age(of: receivedAt, now: now))")
            .monospacedDigit()
            // It lies on the glass, where the grey of a footer is lost over a coloured map.
            .foregroundStyle(Color.primary)
            .frame(maxWidth: .infinity)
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
