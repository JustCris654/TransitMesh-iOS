import Domain
import SwiftUI

/// What a row of departures says. Made while its row is drawn: a list has thousands of rows and shows ten.
nonisolated struct DepartureSummary: Hashable {
    var line: Line
    /// Under the direction, for a train.
    var trainNumber: String?
    var direction: String
    var time: DepartureTime
    /// Clocks of canceled runs that come before `time`.
    var canceled: [String] = []
    /// Clocks of the runs after `time`.
    var later: [String] = []
    var spoken: String
    var trip: TripReference
}

/// Its colours are those of its ground, see `RowGround.tint`.
struct DepartureRow: View {
    let departure: DepartureSummary

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .body) private var badgeColumn = 66

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                tall
            } else {
                // On a phone on its side with large text, "in tempo reale" and its clock leave no room for the direction.
                ViewThatFits(in: .horizontal) {
                    wide
                    tall
                }
            }
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(departure.spoken)
        // Voice Control knows a row by what is written on it, and the sentence changes with each minute.
        .accessibilityInputLabels([departure.line.name, "\(departure.line.name) \(departure.direction)"])
    }

    private var wide: some View {
        HStack(spacing: 12) {
            LineBadge(line: departure.line).frame(minWidth: badgeColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                direction
                otherRuns
            }
            .keepsWords(of: departure.direction, in: .direction)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            DepartureTimeView(time: departure.time).fixedSize()
        }
    }

    private var tall: some View {
        VStack(alignment: .leading, spacing: 6) {
            LineBadge(line: departure.line)
            direction
            DepartureTimeView(time: departure.time, alignment: .leading)
            otherRuns
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var direction: some View {
        Text(departure.direction)
            .font(.direction)
            .strikethrough(departure.time.isCanceled)
            // In a list a text can get the height of fewer lines than it needs.
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var otherRuns: some View {
        if let number = departure.trainNumber { Text(number).font(.detail) }
        if !departure.canceled.isEmpty {
            let clocks = Text(departure.canceled.joined(separator: ", ")).strikethrough()
            Text(departure.canceled.count == 1 ? "\(clocks) cancellata" : "\(clocks) cancellate").inLabel(.canceled)
        }
        if !departure.later.isEmpty { Text("poi \(departure.later.joined(separator: ", "))").font(.detail) }
    }
}

/// A departure on its way, for `LoadingRows`: as high as the row that takes its place.
struct LoadingDeparture: View {
    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: "00000").font(.badge).padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Una direzione").font(.direction)
                Text(verbatim: "poi 00:00, 00:00").font(.detail)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(verbatim: "00").font(.minutes)
                Text(verbatim: "00:00").font(.detail)
            }
        }
        .lineLimit(1)
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}
