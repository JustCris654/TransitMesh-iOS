import Domain
import SwiftUI

struct TripScreen: View {
    @Bindable var model: TripModel

    var body: some View {
        PanelList {
            if let trip = model.trip, let content = model.content {
                Section {
                    TripHeader(line: trip.line, title: title, direction: direction, content: content)
                    if let failure = model.failure {
                        FailureRow(failure: failure, receivedAt: trip.receivedAt, retry: model.retry)
                    }
                    AlertRows(alerts: trip.alerts)
                }
                Section {
                    ForEach(content.rows) { row in
                        NavigationLink(value: Page.stop(row.stop)) {
                            CallRow(
                                row: row, color: trip.line.badgeColor, isFirst: row.id == 0,
                                isLast: row.id == content.rows.count - 1)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .reportsScroll(row.id, to: $model.scroll)
                        .listRowInsets(.vertical, 0)
                    }
                } footer: {
                    if model.failure == nil { AgeText(receivedAt: trip.receivedAt) }
                }
            } else if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: "Carico le fermate")
            }
        }
        .remembersScroll($model.scroll, rows: model.content?.rows.map(\.id) ?? [])
        .environment(\.defaultMinListRowHeight, 1)
        .pageTitle(title, failure: model.failure, receivedAt: model.trip?.receivedAt)
        .whileVisible { model.tick() }
        .whileVisible(id: model.attempt) { await model.refresh() }
    }

    private var title: String {
        [model.reference.line.shortLabel, model.reference.trainNumber, direction].compactMap(\.self).joined(separator: " ")
    }

    private var direction: String? {
        model.reference.headsign.map { String(localized: "per \($0)") }
    }
}

private struct TripHeader: View {
    let line: Line
    /// Of the page.
    let title: String
    let direction: String?
    let content: TripContent

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            LineBadge(line: line)
            VStack(alignment: .leading) {
                if let direction { CutTitle(title: title, text: direction) }
                if let name = line.longName { Text(name) }
                if let name = line.operatorName { Text(name).foregroundStyle(.secondary) }
                if content.isTimetable { Text("Da orario, senza dati in tempo reale") }
            }
            .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
        if content.isCanceled {
            Label("Corsa cancellata", systemImage: "xmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.canceled)
        }
    }
}

/// A stop of the run on the line that joins them all.
private struct CallRow: View {
    let row: TripContent.Row
    let color: LineColor
    let isFirst: Bool
    let isLast: Bool

    @ScaledMetric(relativeTo: .body) private var halfLine = 11
    private let padding: CGFloat = 11

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Color.clear.frame(width: 14)
            PairLayout(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.stop.name)
                        .fontWeight(row.isOwn ? .bold : .regular)
                        .strikethrough(row.isCanceled)
                        .multilineTextAlignment(.leading)
                    if let note = row.note {
                        // The styles add up: a second grey on a passed row could not be read.
                        Text(note).font(.footnote).foregroundStyle(row.isPassed ? .primary : .secondary)
                    }
                    if row.isCanceled { Text("Non ferma qui").font(.footnote).foregroundStyle(.canceled) }
                }
            } trailing: {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { time }
                    VStack(alignment: .leading, spacing: 2) { time }
                }
                .lineLimit(1)
                .layoutPriority(1)
            }
            .padding(.vertical, padding)
        }
        .font(.body)
        .monospacedDigit()
        .foregroundStyle(row.isPassed || row.isCanceled ? .secondary : .primary)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(alignment: .topLeading) { rail }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 28 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    @ViewBuilder private var time: some View {
        if let delay = row.delay { DelayText(delay: delay).font(.footnote) }
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if row.isLive { LiveSymbol() }
            Text(row.clock)
                .fontWeight(row.isOwn ? .bold : .medium)
                .strikethrough(row.isCanceled)
        }
    }

    /// The ring leaves a hole in the line, whatever the fill of the row is.
    private var rail: some View {
        VStack(spacing: 0) {
            Rectangle().fill(isFirst ? .clear : lineColor).frame(width: 4, height: padding + halfLine - 7)
            Circle()
                .fill(row.isOwn ? lineColor : .clear)
                .strokeBorder(lineColor, lineWidth: 3)
                .frame(width: 14, height: 14)
            Rectangle().fill(isLast ? .clear : lineColor).frame(width: 4)
        }
    }

    private var lineColor: Color {
        row.isPassed ? Color(.systemGray3) : Color(color)
    }
}
