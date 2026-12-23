import Domain
import SwiftUI

struct TripScreen: View {
    @Bindable var model: TripModel

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                TripHeader(trip: model.reference, line: model.trip?.line ?? model.reference.line)
                if let trip = model.trip, let content = model.content {
                    if model.failure != nil { freshness(trip.receivedAt) }
                    if content.isCanceled {
                        Label("Corsa cancellata", systemImage: "xmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.canceled)
                            .padding(.vertical, 8)
                    }
                    AlertList(alerts: trip.alerts)
                    ForEach(content.rows) { row in
                        NavigationLink(value: Page.stop(row.stop)) {
                            CallRow(
                                row: row, color: trip.line.badgeColor, isFirst: row.id == 0,
                                isLast: row.id == content.rows.count - 1)
                        }
                        .buttonStyle(.row)
                    }
                    if model.failure == nil { freshness(trip.receivedAt).padding(.vertical, 12).frame(maxWidth: .infinity) }
                } else if let failure = model.failure {
                    Notice(failure: failure, retry: model.retry)
                } else {
                    LoadingRows(text: "Carico le fermate")
                }
            }
            .padding(.horizontal)
            .scrollTargetLayout()
        }
        .remembersScroll($model.scrolled)
        .panelTitle(title)
        .whileVisible { model.tick() }
        .whileVisible(id: model.attempt) { await model.refresh() }
    }

    private var title: String {
        [model.reference.line.shortLabel, model.reference.trainNumber].compactMap(\.self).joined(separator: " ")
            + (model.reference.headsign.map { String(localized: " per \($0)") } ?? "")
    }

    private func freshness(_ receivedAt: Date) -> some View {
        FreshnessLine(receivedAt: receivedAt, failure: model.failure, now: model.now, retry: model.retry)
    }
}

private struct TripHeader: View {
    let trip: TripReference
    let line: Line

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                LineBadge(line: line)
                if let details { Text(details).font(.subheadline).foregroundStyle(.quiet) }
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private var details: String? {
        let parts = [line.longName, line.operatorName].compactMap(\.self).filter { $0 != line.label }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
                    if row.isOwn { Text("La tua fermata").font(.footnote).foregroundStyle(.quiet) }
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
        .foregroundStyle(row.isPassed || row.isCanceled ? .quiet : .primary)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(alignment: .topLeading) { rail }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    private var rail: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                Rectangle().fill(isFirst ? .clear : lineColor).frame(height: padding + halfLine)
                Rectangle().fill(isLast ? .clear : lineColor)
            }
            .frame(width: 4)
            Circle()
                .fill(row.isOwn ? lineColor : Color.panel)
                .strokeBorder(lineColor, lineWidth: 3)
                .frame(width: 14, height: 14)
                .padding(.top, padding + halfLine - 7)
        }
        .frame(width: 14)
    }

    private var lineColor: Color {
        row.isPassed ? Color(.systemGray3) : Color(color)
    }
}
