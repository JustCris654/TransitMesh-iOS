import Domain
import SwiftUI

struct PlaceScreen: View {
    @Bindable var model: PlaceModel

    var body: some View {
        PanelList {
            // The bar cuts a long name, and its end is what tells two stops of the same street apart.
            if model.name.isLongTitle { Text(model.name).font(.headline) }
            // Old rows that have all left say nothing any more.
            if let content = model.content, model.failure == nil || !content.lines.isEmpty {
                Section {
                    if !content.rows.isEmpty {
                        if let failure = model.failure {
                            FailureRow(failure: failure, receivedAt: content.receivedAt, retry: model.retry)
                        }
                        ForEach(content.gaps, id: \.self) { GapRow(text: model.text($0), gap: $0) }
                    }
                    AlertRows(alerts: content.alerts)
                }
                Section {
                    if content.rows.isEmpty { nothing(in: content) } else { departures(content) }
                } header: {
                    if !model.chosen.isEmpty { ChosenLines(model: model) }
                } footer: {
                    if model.failure == nil, !content.rows.isEmpty { AgeText(receivedAt: content.receivedAt) }
                }
            } else if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: "Carico le partenze")
            }
        }
        .remembersScroll($model.scroll, rows: model.content?.rows.map(\.id) ?? [])
        .pageTitle(
            model.name, detail: model.place?.locality, failure: model.failure, receivedAt: model.content?.receivedAt
        )
        .toolbar {
            if let lines = model.content?.lines, !lines.isEmpty { DepartureMenu(model: model, lines: lines) }
        }
        .whileVisible { await model.tick() }
        .whileVisible(id: model.query) { await model.refresh() }
    }

    @ViewBuilder private func departures(_ content: PlaceContent) -> some View {
        let whole = content.missingFrom ?? content.rows.count
        rows(content.rows[..<whole])
        if content.missingFrom != nil { MissingRow(isComing: model.failure == nil) }
        rows(content.rows[whole...])
        if model.isMoreComing, model.failure == nil {
            ProgressView().frame(maxWidth: .infinity)
        } else if model.canShowMore {
            Button("Mostra altre partenze", action: model.showMore)
        }
    }

    private func rows(_ rows: ArraySlice<PlaceContent.Row>) -> some View {
        ForEach(rows) { PlaceRow(row: $0, model: model).reportsScroll($0.id, to: $model.scroll) }
    }

    @ViewBuilder private func nothing(in content: PlaceContent) -> some View {
        if let failure = model.failure {
            Notice(failure: failure, retry: model.retry)
        } else if let gap = content.gaps.first {
            Notice(title: model.text(gap), symbol: "exclamationmark.circle", action: model.retry)
        } else {
            let hours = Int(content.window.components.seconds / 3600)
            let showMore: (() -> Void)? = model.canShowMore ? { model.showMore() } : nil
            Notice(
                title: String(localized: "Nessuna partenza nelle prossime \(hours) ore"), symbol: "clock",
                actionTitle: "Cerca più avanti", action: showMore)
        }
    }
}

private struct PlaceRow: View {
    let row: PlaceContent.Row
    let model: PlaceModel

    var body: some View {
        let departure = DepartureSummary(row, now: model.now)
        NavigationLink(value: Page.trip(departure.trip)) {
            DepartureRow(departure: departure)
        }
        .navigationLinkIndicatorVisibility(.hidden)
    }
}

/// Why some departures can be missing, and how old those that stay are.
private struct GapRow: View {
    let text: String
    let gap: PlaceContent.Gap

    var body: some View {
        Label {
            Text(text)
            if case .silent(_, let since?) = gap { AgeOfRows(receivedAt: since) }
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.late)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Between the runs that are all here and the others, of which only the first ones of each line are known.
private struct MissingRow: View {
    let isComing: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isComing { ProgressView() }
            Text("Da qui mancano delle partenze").font(.footnote)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The order of the rows, and the lines to keep. The symbol takes the accent colour while some lines are hidden:
/// another symbol would make the button again and close the menu at the first choice.
private struct DepartureMenu: View {
    let model: PlaceModel
    let lines: [Line]

    var body: some View {
        Menu {
            Picker("Ordine", selection: Binding(get: { model.order }, set: model.choose)) {
                Label("Per linea", systemImage: "list.bullet").tag(DepartureOrder.line)
                Label("Per orario", systemImage: "clock").tag(DepartureOrder.time)
            }
            if lines.count > 1 {
                Section("Mostra solo") {
                    ForEach(lines, id: \.id) { line in
                        let key = LineKey(line)
                        Toggle(isOn: Binding(get: { model.chosen.contains(key) }, set: { _ in model.toggle(key) })) {
                            Label(line.spokenName, systemImage: line.symbol)
                        }
                        .menuActionDismissBehavior(.disabled)
                    }
                }
            }
        } label: {
            Label("Ordine e linee", systemImage: "line.3.horizontal.decrease")
        }
        .tint(model.chosen.isEmpty ? nil : .accentColor)
    }
}

/// Says that the list is not all, and gives the rest back. Also when the chosen lines have no departures now.
private struct ChosenLines: View {
    let model: PlaceModel

    var body: some View {
        PairLayout {
            Text("Solo \(names.formatted(.list(type: .and)))").foregroundStyle(Color.primary)
        } trailing: {
            Button(action: model.showAllLines) { Text("Mostra tutte").frame(minHeight: 44).contentShape(.rect) }
        }
    }

    private var names: [String] {
        model.chosen.sorted().map(\.name)
    }
}
