import Domain
import SwiftUI

struct PlaceScreen: View {
    @Bindable var model: PlaceModel

    var body: some View {
        PanelList {
            // The bar cuts a long name, and its end is what tells two stops of the same street apart.
            if model.name.isLongTitle { Text(model.name).font(.headline) }
            if let content = model.content, let receivedAt = model.receivedAt, !isWithoutAnswer {
                Section {
                    if let failure = model.failure {
                        FailureRow(failure: failure, receivedAt: receivedAt, retry: model.retry)
                    }
                    if !content.rows.isEmpty {
                        ForEach(model.gaps, id: \.self) { gap in
                            Label {
                                Text(gap)
                            } icon: {
                                Image(systemName: "exclamationmark.circle").foregroundStyle(.late)
                            }
                        }
                    }
                    AlertRows(alerts: model.alerts)
                }
                if content.rows.isEmpty {
                    nothing
                } else {
                    Section {
                        rows(content.rows)
                        more
                    } header: {
                        if !model.chosen.isEmpty { ChosenLines(model: model, lines: content.lines) }
                    } footer: {
                        if model.failure == nil { AgeText(receivedAt: receivedAt) }
                    }
                }
            } else if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: "Carico le partenze")
            }
        }
        .remembersScroll($model.scroll, rows: model.content?.rows.map(\.id) ?? [])
        .pageTitle(model.name, detail: model.place?.locality, failure: model.failure, receivedAt: model.receivedAt)
        .toolbar {
            if let lines = model.content?.lines, !lines.isEmpty { DepartureMenu(model: model, lines: lines) }
        }
        .whileVisible { model.tick() }
        .whileVisible(id: model.query) { await model.refresh() }
    }

    /// Old rows that have all left say nothing any more.
    private var isWithoutAnswer: Bool {
        model.failure != nil && model.content?.rows.isEmpty == true
    }

    private func rows(_ rows: [PlaceContent.Row]) -> some View {
        ForEach(rows) { row in
            NavigationLink(value: Page.trip(row.departure.trip)) {
                DepartureRow(departure: row.departure)
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .reportsScroll(row.id, to: $model.scroll)
        }
    }

    @ViewBuilder private var nothing: some View {
        if let gap = model.gaps.first {
            Notice(title: gap, symbol: "exclamationmark.circle", action: model.retry)
        } else {
            let hours = Int((model.shownWindow ?? .zero).components.seconds / 3600)
            let showMore: (() -> Void)? = model.nextWindow == nil ? nil : { model.showMore() }
            Notice(
                title: String(localized: "Nessuna partenza nelle prossime \(hours) ore"), symbol: "clock",
                actionTitle: "Cerca più avanti", action: showMore)
        }
    }

    @ViewBuilder private var more: some View {
        if model.shownWindow != model.query.window {
            ProgressView().frame(maxWidth: .infinity)
        } else if model.nextWindow != nil {
            Button("Mostra altre partenze", action: model.showMore)
        }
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

/// Says that the list is not all, and gives the rest back.
private struct ChosenLines: View {
    let model: PlaceModel
    let lines: [Line]

    var body: some View {
        PairLayout {
            Text("Solo \(names.formatted(.list(type: .and)))").foregroundStyle(Color.primary)
        } trailing: {
            Button(action: model.showAllLines) { Text("Mostra tutte").frame(minHeight: 44).contentShape(.rect) }
        }
    }

    private var names: [String] {
        lines.filter { model.chosen.contains(LineKey($0)) }.map(\.label)
    }
}
