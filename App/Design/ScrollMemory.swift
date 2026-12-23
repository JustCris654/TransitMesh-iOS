import SwiftUI

extension EnvironmentValues {
    /// Where the visible part of a `PanelList` starts on the screen: under the bar.
    @Entry var listTop: CGFloat = 0
}

extension View {
    /// Opens a list at `row` as soon as it has rows. The model that keeps `row` outlives the list when the phone is
    /// turned, and the rows write it with `reportsScroll`.
    ///
    /// `scrollPosition` is only for a scroll view: on a list it does nothing.
    func opensAt(_ row: (some Hashable)?, hasRows: Bool) -> some View {
        ScrollViewReader { list in
            onChange(of: hasRows, initial: true) {
                if hasRows, let row { list.scrollTo(row, anchor: .top) }
            }
        }
    }

    /// `row` becomes `id` while this row is the first visible one of its `PanelList`.
    func reportsScroll<ID: Hashable>(_ id: ID, to row: Binding<ID?>) -> some View {
        self.id(id).modifier(ReportsScroll(id: id, row: row))
    }
}

private struct ReportsScroll<ID: Hashable>: ViewModifier {
    let id: ID
    @Binding var row: ID?
    @Environment(\.listTop) private var top

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { [top] proxy in
            // A list has no `.scrollView` space either.
            let frame = proxy.frame(in: .global)
            // Half a row is enough to be the first: a list that opens at a row stops a little before or after it.
            return frame.minY <= top + frame.height / 2 && frame.maxY > top + frame.height / 2
        } action: { isFirst in
            if isFirst { row = id }
        }
    }
}
