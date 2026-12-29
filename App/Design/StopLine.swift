import Domain
import SwiftUI

// The stops of a trip or of a journey, one under the other, on the line that joins them all.

/// The part of the line that belongs to one row, for `on(_:)`. Rows without a vertical inset join into one line.
struct Rail: View {
    enum Stroke: Hashable {
        case vehicle(Color)
        case walk
        /// On the own vehicle.
        case own
    }

    struct Ring: Hashable {
        var color: Color
        var isFilled = false
    }

    fileprivate nonisolated static let column: CGFloat = 42
    static let width: CGFloat = 30
    /// Over the first line of the text, which the ring stands next to.
    static let padding: CGFloat = 11

    /// `nil` at the end where the line starts.
    var above: Stroke?
    /// At the first line of the text. `nil`: the line goes through the whole row.
    var ring: Ring?
    /// In the middle of the row, instead of a ring.
    var vehicle: Line?
    /// `nil` at the end.
    var below: Stroke?

    @ScaledMetric(relativeTo: .body) private var halfLine = 11

    var body: some View {
        VStack(spacing: 0) {
            // The ring leaves a hole in the line, whatever the fill of the row is.
            if let ring {
                line(above).frame(height: Self.padding + halfLine - 8)
                Circle()
                    .fill(ring.isFilled ? ring.color : .clear)
                    .strokeBorder(ring.color, lineWidth: 4)
                    .frame(width: 16, height: 16)
            } else if let vehicle {
                line(above)
                VehicleDisc(line: vehicle).padding(.vertical, 3)
            }
            line(below)
        }
        .frame(width: Self.width)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func line(_ stroke: Stroke?) -> some View {
        switch stroke {
        case .vehicle(let color):
            Rectangle().fill(color).frame(width: 6)
        case .walk: Dots(length: 4, distance: 8).fill(Color(.systemGray))
        case .own: Dots(length: 11, distance: 16).fill(Color(.systemGray))
        case nil: Color.clear
        }
    }
}

extension View {
    /// A row of the line: its text goes at the right of `rail`.
    func on(_ rail: Rail) -> some View {
        // A stack that gets just the height it needs shares it out badly, and cuts the end of a text of two lines.
        fixedSize(horizontal: false, vertical: true)
            .padding(.leading, Rail.column)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(alignment: .topLeading) { rail }
            .alignmentGuide(.listRowSeparatorLeading) { _ in Rail.column }
    }
}

/// Dots, or dashes, at about this distance, as many as fit: so the parts of two rows join without a jump.
private nonisolated struct Dots: Shape {
    let length: CGFloat
    let distance: CGFloat

    func path(in rect: CGRect) -> Path {
        let count = max(1, (rect.height / distance).rounded())
        // The part of a row over its ring can be shorter than a dash.
        let length = min(length, rect.height)
        return Path { path in
            for index in stride(from: 0.5, to: count, by: 1) {
                let middle = rect.minY + index * rect.height / count
                path.addRoundedRect(
                    in: CGRect(x: rect.midX - 2, y: middle - length / 2, width: 4, height: length),
                    cornerSize: CGSize(width: 2, height: min(2, length / 2)))
            }
        }
    }
}

/// A stop on the line that joins them all, with its time.
struct StopRow: View {
    let name: String
    /// Under it.
    var note: String?
    /// A part of its time.
    var day: String?
    let clock: String
    var delay: Delay?
    var isLive: Bool
    /// Where the traveller gets on, or off.
    var isOwn: Bool
    var isPassed: Bool
    /// The vehicle has left it, so the line is grey here. Not the same as `isPassed`: it can be late.
    var isBehind: Bool
    var isCanceled: Bool
    let line: Line
    var isFirst: Bool
    var isLast: Bool
    let spoken: String

    var body: some View {
        PairLayout(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.row, weight: isOwn ? .bold : .regular)
                    .strikethrough(isCanceled)
                    .multilineTextAlignment(.leading)
                if let note { Text(note).font(.detail, weight: .semibold) }
                if let day { Text(day).font(.detail) }
                if isCanceled { Text("Non ferma qui").inLabel(.canceled) }
            }
        } trailing: {
            StopTime(clock: clock, delay: delay, isLive: isLive, isBold: isOwn, isCanceled: isCanceled)
        }
        .padding(.vertical, Rail.padding)
        .font(.row)
        .foregroundStyle(isPassed || isCanceled ? Color.quiet : .primary)
        .on(
            Rail(
                above: isFirst ? nil : .vehicle(rail), ring: .init(color: rail, isFilled: isOwn),
                below: isLast ? nil : .vehicle(rail))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var rail: Color { isBehind ? .railBehind : line.tint.rail }
}

extension View {
    /// The vehicle between two stops, with a text at its right. `isFirst`: it has not left the first one yet.
    func onVehicle(of line: Line, isFirst: Bool = false) -> some View {
        padding(.vertical, 6)
            .on(Rail(above: isFirst ? nil : .vehicle(.railBehind), vehicle: line, below: .vehicle(line.tint.rail)))
    }
}

/// In the exact colour of its line, as its badge. As the rail it does not grow with the text.
struct VehicleDisc: View {
    let line: Line

    var body: some View {
        Image(systemName: line.symbol)
            .resizable()
            .scaledToFit()
            .padding(7)
            .foregroundStyle(Color(line.readableTextColor))
            .frame(width: Rail.width, height: Rail.width)
            .background(Color(line.badgeColor), in: .circle)
            // As on a badge: a white line on a white card, a black one on a black card.
            .overlay { Circle().strokeBorder(.primary.opacity(0.2)) }
            .accessibilityHidden(true)
    }
}

extension Color {
    /// Of the line between the stops that the vehicle has left.
    fileprivate static let railBehind = Color(.systemGray3)
}

/// The time at a stop, at the right of its name.
struct StopTime: View {
    let clock: String
    /// `nil` also when it was said already.
    var delay: Delay?
    /// Predicted or measured, and not too long ago.
    var isLive: Bool
    var isBold: Bool
    var isCanceled: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // A stack that gets just the width it needs shares it out badly, and cuts the clock.
            HStack(alignment: .firstTextBaseline, spacing: 10) { parts }.fixedSize()
            VStack(alignment: .leading, spacing: 2) { parts }
        }
        .lineLimit(1)
        .layoutPriority(1)
    }

    @ViewBuilder private var parts: some View {
        if let delay { DelayText(delay: delay) }
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if isLive { LiveSymbol() }
            Text(clock)
                .font(.row, weight: isBold ? .bold : .regular)
                .strikethrough(isCanceled)
        }
    }
}
