import Domain
import SwiftUI

// The states of every list, as rows of a `List`: `LoadingRows`, `Notice` for an empty or failed one without rows,
// `FailureRow` over old rows, `AgeText` under fresh ones. `pageTitle` says that the rows are old also when they hide
// their `FailureRow`.

/// Rows with the final shape, without text. After a second they say what is coming.
struct LoadingRows<Row: View>: View {
    let text: LocalizedStringKey
    @ViewBuilder let row: (Int) -> Row

    @State private var isSlow = false

    var body: some View {
        Section {
            ForEach(0..<5, id: \.self) { index in
                row(index)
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

extension LoadingRows where Row == LoadingLine {
    /// Rows of one line, as most lists have.
    init(text: LocalizedStringKey) {
        self.init(text: text) { LoadingLine(isLong: $0.isMultiple(of: 2)) }
    }
}

struct LoadingLine: View {
    let isLong: Bool

    var body: some View {
        HStack {
            Text(verbatim: "0000")
            Text(verbatim: isLong ? "Una direzione lunga" : "Una direzione")
            Spacer()
            Text(verbatim: "00 min")
        }
        .padding(.vertical, 10)
    }
}

/// Instead of the rows, when there are none: why, and what to do.
struct Notice: View {
    struct Action {
        let title: LocalizedStringKey
        let run: () -> Void
    }

    let title: String
    var detail: String?
    var symbol: String
    var actionTitle: LocalizedStringKey = "Riprova"
    var action: (() -> Void)?
    /// What else to try, after `action`.
    var others: [Action] = []

    var body: some View {
        ContentUnavailableView {
            // In a list a title without a button under it can be cut to one line.
            Label {
                Text(title).font(.direction).fixedSize(horizontal: false, vertical: true)
                    // The system puts the button right under a title without a detail.
                    .padding(.bottom, detail == nil ? 8 : 0)
            } icon: {
                Image(systemName: symbol)
            }
        } description: {
            // In a list a detail that has just come can be cut to one line. The grey of the system has 3:1.
            if let detail { Text(detail).font(.row).fixedSize(horizontal: false, vertical: true).foregroundStyle(.quiet) }
        } actions: {
            let all = (action.map { [Action(title: actionTitle, run: $0)] } ?? []) + others
            ForEach(all.indices, id: \.self) { Button(all[$0].title, action: all[$0].run) }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
        .rowGround(.panel)
    }
}

extension Notice {
    init(failure: BackendError, retry: @escaping () -> Void) {
        self.init(
            title: failure.title, detail: failure.detail, symbol: failure.symbol,
            action: Refresh.pause(after: failure) == nil ? nil : retry)
    }
}

extension BackendError {
    var symbol: String { self == .offline ? "wifi.slash" : "exclamationmark.circle" }
}

/// Over rows that an update could not replace: why they are old, and how old.
struct FailureRow: View {
    let failure: BackendError
    let receivedAt: Date
    let retry: () -> Void

    var body: some View {
        PairLayout {
            AttentionLabel(symbol: failure.symbol) {
                Text(failure == .offline ? "Sei offline" : "Impossibile aggiornare").font(.row, weight: .semibold)
                AgeOfRows(receivedAt: receivedAt)
            }
            .accessibilityElement(children: .combine)
        } trailing: {
            Button(action: retry) { Text("Riprova").foregroundStyle(.tint).frame(minHeight: 44).contentShape(.rect) }
                .buttonStyle(.borderless)
        }
        .rowGround(.attention)
    }
}

/// Second line of a row that says why others are old.
struct AgeOfRows: View {
    let receivedAt: Date

    var body: some View {
        Ticking { now in
            Text("Ultimo aggiornamento: \(Texts.age(of: receivedAt, now: now))")
                .accessibilityLabel("Ultimo aggiornamento: \(Texts.age(of: receivedAt, now: now, isSpoken: true))")
        }
        .font(.detail)
    }
}

/// Under fresh rows.
struct AgeText: View {
    let receivedAt: Date

    var body: some View {
        Ticking { now in
            Text("Aggiornato \(Texts.age(of: receivedAt, now: now))")
                .accessibilityLabel("Aggiornato \(Texts.age(of: receivedAt, now: now, isSpoken: true))")
        }
        .frame(maxWidth: .infinity)
    }
}

/// The title of a page again, as a row of its list, when the bar cuts it: its end is what tells two stops of the same
/// street apart.
struct CutTitle: View {
    let title: String
    /// What the list says of it, when that is not all.
    var text: String?
    /// Under it in the bar.
    var detail = ""
    /// Beside it in the bar.
    var buttons = 0

    @Environment(\.pageWidth) private var width
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if isCut { Text(text ?? title).font(.row, weight: .semibold).rowGround(.panel) }
    }

    /// The bar does not tell it. Measured on iOS 27: the way back and the margins take 88 points, a button up to 66. Over
    /// a detail the title is smaller, and it does not grow with the largest sizes of the text.
    private var isCut: Bool {
        let size = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(textSize, .xxLarge)))
        let font = UIFontMetrics(forTextStyle: .headline).scaledFont(for: Typeface.uiFont(.sectionTitle), compatibleWith: size)
        return width > 0 && title.size(withAttributes: [.font: font]).width > width - 88 - CGFloat(buttons) * 66
    }
}

extension View {
    /// The title of a page with data, and a detail under it. While the updates fail, the age of the data takes the place
    /// of the detail: it stays in sight wherever the list is. `receivedAt` `nil`: no data yet, the page says why.
    func pageTitle(_ title: String, detail: String? = nil, failure: BackendError? = nil, receivedAt: Date? = nil) -> some View {
        navigationTitle(title)
            .toolbar {
                if let failure, let receivedAt {
                    ToolbarItem(placement: .subtitle) { OldData(failure: failure, receivedAt: receivedAt) }
                } else if let detail, !detail.isEmpty {
                    ToolbarItem(placement: .subtitle) { Subtitle(text: detail) }
                }
            }
    }
}

/// Not `navigationSubtitle`: on a page that takes the place of another one, iOS 27 lets it grow with the text, and it
/// pushes the title out of the bar.
private struct Subtitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.detail)
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

private struct OldData: View {
    let failure: BackendError
    let receivedAt: Date

    var body: some View {
        Ticking { now in
            HStack(spacing: 4) {
                Image(systemName: failure.symbol).imageScale(.small).accessibilityHidden(true)
                text(age: Texts.age(of: receivedAt, now: now))
                    .accessibilityLabel(text(age: Texts.age(of: receivedAt, now: now, isSpoken: true)))
            }
            .font(.detail, weight: .medium)
            .foregroundStyle(.late)
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private func text(age: String) -> Text {
        Text(failure == .offline ? "Offline, aggiornato \(age)" : "Aggiornato \(age)")
    }
}

/// Makes `content` again while a time goes by, and nothing else of the page.
struct Ticking<Content: View>: View {
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { content($0.date) }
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
