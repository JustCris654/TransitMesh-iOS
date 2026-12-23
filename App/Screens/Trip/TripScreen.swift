import Domain
import SwiftUI

struct TripScreen: View {
    @Bindable var model: TripModel

    var body: some View {
        PanelList {
            if let trip = model.trip, let content = model.content {
                Section {
                    TripHeader(line: trip.line)
                    if let failure = model.failure {
                        FailureRow(failure: failure, receivedAt: trip.receivedAt, retry: model.retry)
                    }
                    if content.isCanceled {
                        Label("Corsa cancellata", systemImage: "xmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.canceled)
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
                    if model.failure == nil { AgeText(receivedAt: trip.receivedAt, now: model.now) }
                }
            } else if let failure = model.failure {
                Notice(failure: failure, retry: model.retry)
            } else {
                LoadingRows(text: "Carico le fermate")
            }
        }
        .remembersScroll($model.scroll, rows: model.content?.rows.map(\.id) ?? [])
        .environment(\.defaultMinListRowHeight, 1)
        .navigationTitle(title)
        .whileVisible { model.tick() }
        .whileVisible(id: model.attempt) { await model.refresh() }
    }

    private var title: String {
        [model.reference.line.shortLabel, model.reference.trainNumber].compactMap(\.self).joined(separator: " ")
            + (model.reference.headsign.map { String(localized: " per \($0)") } ?? "")
    }
}

private struct TripHeader: View {
    let line: Line

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            LineBadge(line: line)
            VStack(alignment: .leading) {
                if let name = line.longName { Text(name) }
                if let name = line.operatorName { Text(name).foregroundStyle(.secondary) }
            }
            .font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A stop of the run on the line that joins them all.
private struct CallRow: View {
    let row: TripContent.Row
    let color: LineColor
    let isFirst: Bool
    let isLast: Bool

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var halfLine = 11
    private let padding: CGFloat = 11

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Color.clear.frame(width: 14)
            let layout =
                textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.stop.name)
                        .fontWeight(row.isOwn ? .bold : .regular)
                        .strikethrough(row.isCanceled)
                        .multilineTextAlignment(.leading)
                    if row.isOwn {
                        // The styles add up: a second grey on a passed row could not be read.
                        Text("La tua fermata").font(.footnote).foregroundStyle(row.isPassed ? .primary : .secondary)
                    }
                    if row.isCanceled { Text("Non ferma qui").font(.footnote).foregroundStyle(.canceled) }
                }
                if !textSize.isAccessibilitySize { Spacer(minLength: 4) }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let delay = row.delay { DelayText(delay: delay).font(.footnote) }
                    Text(row.clock)
                        .fontWeight(row.isOwn ? .bold : .medium)
                        .strikethrough(row.isCanceled)
                }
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
