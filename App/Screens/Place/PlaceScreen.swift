import Domain
import SwiftUI

struct PlaceScreen: View {
    @Bindable var model: PlaceModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let content = model.content, let receivedAt = model.receivedAt, !isWithoutAnswer {
                    if model.failure != nil { freshness(receivedAt) }
                    if !content.rows.isEmpty { gaps }
                    AlertList(alerts: model.alerts)
                    if content.rows.isEmpty {
                        nothing
                    } else {
                        DepartureControls(model: model, lines: content.lines)
                        rows(content.rows)
                        more
                    }
                    if model.failure == nil { freshness(receivedAt).padding(.vertical, 12).frame(maxWidth: .infinity) }
                } else if let failure = model.failure {
                    Notice(failure: failure, retry: model.retry)
                } else {
                    LoadingRows(text: "Carico le partenze")
                }
            }
            .padding(.horizontal)
            .scrollTargetLayout()
        }
        .remembersScroll($model.scrolled)
        .panelTitle(model.name, subtitle: model.place?.locality)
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
                VStack(spacing: 0) {
                    DepartureRow(departure: row.departure)
                    Divider()
                }
            }
            .buttonStyle(.row)
        }
    }

    private var gaps: some View {
        ForEach(model.gaps, id: \.self) { gap in
            Label(gap, systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(.late)
                .padding(.vertical, 8)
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
            ProgressView().frame(maxWidth: .infinity, minHeight: 44)
        } else if model.nextWindow != nil {
            Button("Mostra altre partenze", action: model.showMore)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private func freshness(_ receivedAt: Date) -> some View {
        FreshnessLine(receivedAt: receivedAt, failure: model.failure, now: model.now, retry: model.retry)
    }
}

/// The order of the rows, and the lines to keep.
private struct DepartureControls: View {
    let model: PlaceModel
    let lines: [Line]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                Menu {
                    Picker("Ordine", selection: Binding(get: { model.order }, set: model.choose)) {
                        Text("Per linea").tag(DepartureOrder.line)
                        Text("Per orario").tag(DepartureOrder.time)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(model.order == .line ? "Per linea" : "Per orario")
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("Ordine delle partenze")
                .accessibilityValue(model.order == .line ? "Per linea" : "Per orario")
                .padding(.trailing, 8)

                if lines.count > 1 {
                    ForEach(lines, id: \.id) { chip($0) }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func chip(_ line: Line) -> some View {
        let key = LineKey(line)
        let isChosen = model.chosen.contains(key)
        return Button {
            model.toggle(key)
        } label: {
            HStack(spacing: 3) {
                if isChosen { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                LineBadge(line: line)
            }
            .padding(4)
            .background { if isChosen { RoundedRectangle(cornerRadius: 9).strokeBorder(.primary, lineWidth: 2) } }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Solo \(line.spokenName)")
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
        .buttonStyle(.plain)
    }
}
