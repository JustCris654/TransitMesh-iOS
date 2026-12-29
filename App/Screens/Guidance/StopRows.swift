import SwiftUI

/// The stops of the ride that are left, with the vehicle after the one that it has passed.
struct StopsSection: View {
    let stops: GuidanceStops
    @Binding var showsAll: Bool

    var body: some View {
        let hidden = showsAll ? 0..<0 : stops.hidden
        Section {
            ForEach(stops.rows.enumerated(), id: \.element.id) { index, row in
                if index == hidden.lowerBound, !hidden.isEmpty {
                    more(hidden.count, row)
                } else if !hidden.contains(index) {
                    StopRow(
                        name: row.name, note: row.isExit ? String(localized: "La tua fermata") : nil, clock: row.clock,
                        delay: row.delay, isLive: row.isLive, isOwn: row.isExit, isPassed: row.isPassed,
                        isBehind: index == 0, isCanceled: row.isCanceled, line: row.line, isFirst: index == 0,
                        isLast: row.isExit,
                        spoken: row.spoken)
                    if index == 0 { place(of: row) }
                }
            }
            .listRowInsets(.vertical, 0)
            .listRowSeparator(.hidden)
        }
    }

    private func place(of row: GuidanceStops.Row) -> some View {
        Text(stops.isSeen ? "Sei qui" : "Secondo l'orario sei qui").font(.row, weight: .semibold).onVehicle(of: row.line)
    }

    private func more(_ count: Int, _ row: GuidanceStops.Row) -> some View {
        Button {
            withAnimation { showsAll = true }
        } label: {
            Text("altre \(count) fermate").font(.detail).on(Rail(below: .vehicle(row.line.tint.rail)))
        }
    }
}
