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
                    // A detour, or a feed without the lines of its runs.
                    if let motion = model.motion, content.next == nil {
                        VehicleRow(line: trip.line, motion: motion).listRowInsets(.vertical, 0)
                    }
                    AlertRows(alerts: trip.alerts)
                }
                Section {
                    ForEach(model.rows, id: \.self) { index in
                        Group {
                            if content.rows.indices.contains(index) {
                                let row = content.rows[index]
                                NavigationLink(value: Page.stop(row.stop)) {
                                    CallRow(
                                        row: row, color: trip.line.badgeColor, isFirst: row.id == 0,
                                        isLast: row.id == content.rows.count - 1)
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                            } else if let motion = model.motion {
                                VehicleRow(line: trip.line, motion: motion, next: content.next.map { content.rows[$0] })
                            }
                        }
                        .reportsScroll(index, to: $model.scroll)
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
        .remembersScroll($model.scroll, rows: model.rows)
        .environment(\.defaultMinListRowHeight, 1)
        .pageTitle(title, failure: model.failure, receivedAt: model.trip?.receivedAt)
        .whileVisible { model.tick() }
        .whileVisible(id: model.attempt) { await model.refresh() }
        .whileVisible(id: model.trip == nil) { await model.follow() }
    }

    private var title: String {
        [model.reference.line.shortLabel, model.reference.trainNumber, direction].compactMap(\.self).joined(separator: " ")
    }

    private var direction: String? {
        // Who opens a vehicle of the map does not know it yet.
        (model.reference.headsign ?? model.trip?.headsign).map { String(localized: "per \($0)") }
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

/// The vehicle, before the stop where it goes. A tap shows it on the map.
private struct VehicleRow: View {
    let line: Line
    let motion: VehicleMotion
    /// `nil`: it is not on the line.
    var next: TripContent.Row?

    @Environment(Router.self) private var router
    @Environment(MapModel.self) private var map

    var body: some View {
        // Also for the voice: the age goes on when no answer comes any more.
        Ticking { now in row(at: now) }
    }

    private func row(at now: Date) -> some View {
        Button {
            map.show(motion.place.coordinate)
            if router.height == .full { router.height = .half }
        } label: {
            if let next {
                let color = Color(line.badgeColor)
                VehicleAge(motion: motion)
                    .font(.subheadline)
                    .padding(.vertical, 6)
                    .on(Rail(above: next.id == 0 ? nil : .vehicle(Color(.systemGray3)), below: .vehicle(color)))
                    .overlay(alignment: .leading) {
                        // As the rail it does not grow with the text.
                        Image(systemName: line.symbol)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                            .foregroundStyle(Color(line.readableTextColor))
                            .frame(width: 26, height: 26)
                            .background(color, in: .circle)
                            .overlay { Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 0.5) }
                            .frame(width: Rail.width)
                    }
                    .contentShape(.rect)
            } else {
                Label {
                    VehicleAge(motion: motion)
                } icon: {
                    Image(systemName: line.symbol)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(at: now))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Mostra sulla mappa")
    }

    private func spoken(at now: Date) -> String {
        [
            String(localized: "Il mezzo è qui"), next.map { String(localized: "Prossima fermata: \($0.stop.name)") },
            motion.age(at: now, isSpoken: true),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }
}

/// A stop of the run on the line that joins them all.
private struct CallRow: View {
    let row: TripContent.Row
    let color: LineColor
    let isFirst: Bool
    let isLast: Bool

    var body: some View {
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
            StopTime(
                clock: row.clock, delay: row.delay, isLive: row.isLive, isBold: row.isOwn, isCanceled: row.isCanceled)
        }
        .padding(.vertical, Rail.padding)
        .font(.body)
        .foregroundStyle(row.isPassed || row.isCanceled ? .secondary : .primary)
        .on(
            Rail(
                above: isFirst ? nil : .vehicle(lineColor), ring: .init(color: lineColor, isFilled: row.isOwn),
                below: isLast ? nil : .vehicle(lineColor))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    private var lineColor: Color {
        row.isPassed ? Color(.systemGray3) : Color(color)
    }
}
