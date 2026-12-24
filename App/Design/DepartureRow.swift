import Domain
import SwiftUI

/// What a row of departures says. Made while its row is drawn: a list has thousands of rows and shows ten.
nonisolated struct DepartureSummary: Hashable {
    var line: Line
    /// Next to the line, for a train.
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

struct DepartureRow: View {
    let departure: DepartureSummary

    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .subheadline) private var badgeColumn = 74

    var body: some View {
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        LineBadge(line: departure.line)
                        trainNumber
                    }
                    Text(departure.direction)
                    DepartureTimeView(time: departure.time, alignment: .leading)
                    otherRuns
                }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        LineBadge(line: departure.line)
                        trainNumber
                    }
                    .frame(minWidth: badgeColumn, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(departure.direction).lineLimit(2)
                        otherRuns
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                    Spacer(minLength: 4)
                    DepartureTimeView(time: departure.time).fixedSize()
                }
            }
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(departure.spoken)
        // Voice Control knows a row by what is written on it, and the sentence changes with each minute.
        .accessibilityInputLabels([departure.line.name, "\(departure.line.name) \(departure.direction)"])
    }

    @ViewBuilder private var trainNumber: some View {
        if let number = departure.trainNumber {
            Text(number).font(.footnote).monospacedDigit()
        }
    }

    @ViewBuilder private var otherRuns: some View {
        if !departure.canceled.isEmpty {
            let clocks = Text(departure.canceled.joined(separator: ", ")).strikethrough()
            Text(departure.canceled.count == 1 ? "\(clocks) cancellata" : "\(clocks) cancellate")
                .font(.footnote).monospacedDigit().foregroundStyle(.canceled)
        }
        if !departure.later.isEmpty {
            Text("poi \(departure.later.joined(separator: ", "))")
                .font(.footnote).monospacedDigit()
        }
    }
}
