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

    fileprivate nonisolated static let column: CGFloat = 28
    static let width: CGFloat = 14
    /// Over the first line of the text, which the ring stands next to.
    static let padding: CGFloat = 11

    /// `nil` at the end where the line starts.
    var above: Stroke?
    /// At the first line of the text. `nil`: the line goes through the whole row.
    var ring: Ring?
    /// `nil` at the end.
    var below: Stroke?

    @ScaledMetric(relativeTo: .body) private var halfLine = 11

    var body: some View {
        VStack(spacing: 0) {
            // The ring leaves a hole in the line, whatever the fill of the row is.
            if let ring {
                line(above).frame(height: Self.padding + halfLine - 7)
                Circle()
                    .fill(ring.isFilled ? ring.color : .clear)
                    .strokeBorder(ring.color, lineWidth: 3)
                    .strokeBorder(Self.edge, lineWidth: 0.5)
                    .frame(width: 14, height: 14)
            }
            line(below)
        }
        .frame(width: Self.width)
        .accessibilityHidden(true)
    }

    /// As on a badge: a yellow line on a white panel, a black one on a black panel.
    private static let edge = Color.primary.opacity(0.2)

    @ViewBuilder private func line(_ stroke: Stroke?) -> some View {
        switch stroke {
        case .vehicle(let color):
            Rectangle().fill(color).frame(width: 4).background { Self.edge.padding(.horizontal, -0.5) }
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
        .monospacedDigit()
        .lineLimit(1)
        .layoutPriority(1)
    }

    @ViewBuilder private var parts: some View {
        if let delay { DelayText(delay: delay).font(.footnote) }
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if isLive { LiveSymbol() }
            Text(clock)
                .fontWeight(isBold ? .bold : .medium)
                .strikethrough(isCanceled)
        }
    }
}
