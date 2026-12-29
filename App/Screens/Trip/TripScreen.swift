import Domain
import SwiftUI

struct TripScreen: View {
    let model: TripModel

    var body: some View {
        PanelList(tint: model.reference.line.tint) {
            if let trip = model.trip, let content = model.content {
                Section {
                    TripHeader(trip: trip, title: title, direction: direction, content: content)
                    if let failure = model.failure {
                        FailureRow(failure: failure, receivedAt: trip.receivedAt, retry: model.retry)
                    }
                    // A detour, or a feed without the lines of its runs.
                    if let motion = model.motion, content.next == nil {
                        VehicleRow(line: trip.line, motion: motion)
                    }
                    AlertRows(alerts: trip.alerts)
                }
                Section {
                    ForEach(model.rows, id: \.self) { index in
                        Group {
                            if content.rows.indices.contains(index) {
                                let row = content.rows[index]
                                NavigationLink(value: Page.stop(row.stop)) {
                                    StopRow(
                                        name: row.stop.name, note: row.isOwn ? String(localized: "La tua fermata") : nil,
                                        day: row.day, clock: row.clock, delay: row.delay, isLive: row.isLive, isOwn: row.isOwn,
                                        isPassed: row.isPassed, isBehind: row.isBehind, isCanceled: row.isCanceled,
                                        line: trip.line, isFirst: row.id == 0,
                                        isLast: row.id == content.rows.count - 1, spoken: row.spoken)
                                }
                                .navigationLinkIndicatorVisibility(.hidden)
                                .getsFocusBack { $0 == .stop(row.stop) }
                            } else if let motion = model.motion {
                                VehicleRow(line: trip.line, motion: motion, next: content.next.map { content.rows[$0] })
                            }
                        }
                        .reportsScroll(index, to: model.scroll)
                        .listRowInsets(.vertical, 0)
                        .listRowSeparator(.hidden)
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
        .remembersScroll(model.scroll, rows: model.rows)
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
    let trip: Trip
    /// Of the page.
    let title: String
    let direction: String?
    let content: TripContent

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Beside a badge in the largest text there is room for one word in a line.
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            LineBadge(line: trip.line)
            VStack(alignment: .leading) {
                if let direction { CutTitle(title: title, text: direction) }
                if let name = trip.line.longName { Text(name) }
                if let name = trip.line.operatorName { Text(name).foregroundStyle(.quiet) }
                // When the data do not say so it can also mean that nobody says it.
                if trip.takesBicycles { Text("Bici ammessa") }
                if content.isTimetable { Text("Da orario, senza dati in tempo reale") }
            }
            .font(.detail)
        }
        .accessibilityElement(children: .combine)
        .rowGround(.panel)
        if content.isCanceled {
            Label("Corsa cancellata", systemImage: "xmark.circle.fill")
                .inLabel(.canceled)
                .rowGround(.panel)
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
                texts.onVehicle(of: line, isFirst: next.id == 0).contentShape(.rect)
            } else {
                HStack(spacing: 12) {
                    VehicleDisc(line: line)
                    texts
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(at: now))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Mostra sulla mappa")
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Il mezzo è qui").font(.row, weight: .semibold)
            VehicleAge(motion: motion).font(.detail)
        }
        .multilineTextAlignment(.leading)
    }

    private func spoken(at now: Date) -> String {
        [
            String(localized: "Il mezzo è qui"), next.map { String(localized: "Prossima fermata: \($0.stop.name)") },
            motion.age(at: now, isSpoken: true),
        ]
        .compactMap(\.self).joined(separator: ", ")
    }
}
