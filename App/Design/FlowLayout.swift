import SwiftUI

/// One after the other, as words in a text: what does not fit goes to the next line and is never cut.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(of: subviews, width: proposal.width ?? .infinity)
        return CGSize(
            width: lines.map(\.width).max() ?? 0,
            height: lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(of: subviews, width: bounds.width) {
            var x = bounds.minX
            for (index, size) in line.items {
                subviews[index].place(
                    at: CGPoint(x: x, y: y + line.height / 2), anchor: .leading, proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private struct Line {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func lines(of subviews: Subviews, width: CGFloat) -> [Line] {
        var lines = [Line()]
        for index in subviews.indices {
            // Its own width, also for a view that would take all of it. A text wider than the whole line is broken inside.
            var size = subviews[index].sizeThatFits(.unspecified)
            if size.width > width { size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            // The wait of a journey, which is only a gap in its bar.
            if size.width == 0 { continue }
            // Half a point: a size that was rounded must not start a new line.
            if let last = lines.last, !last.items.isEmpty, last.width + spacing + size.width > width + 0.5 {
                lines.append(Line())
            }
            let end = lines.count - 1
            lines[end].width += (lines[end].items.isEmpty ? 0 : spacing) + size.width
            lines[end].height = max(lines[end].height, size.height)
            lines[end].items.append((index, size))
        }
        return lines
    }
}

extension View {
    /// For `ViewThatFits`: at least as wide as the widest word of `text`, which would break in less. The rest of its content
    /// takes the width that there is.
    func keepsWords(of text: String, in role: TextRole) -> some View {
        // A line can end after a hyphen too.
        let words = text.replacing(" ", with: "\n").replacing("-", with: "-\n")
        return ZStack(alignment: .topLeading) {
            // From the top: a list makes a row higher when one of its texts begins over it, also a hidden one.
            Text(words).font(role).fixedSize().frame(height: 0, alignment: .top).hidden()
            frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
        }
    }
}
