import SwiftUI

extension View {
    /// Keeps the row at the top of a scroll view in a model, which outlives the view when the phone is turned.
    /// Setting `row` scrolls there.
    func remembersScroll<ID: Hashable & Sendable>(_ row: Binding<ID?>) -> some View {
        modifier(ScrollMemory(row: row))
    }
}

private struct ScrollMemory<ID: Hashable & Sendable>: ViewModifier {
    @Binding var row: ID?
    @State private var position = ScrollPosition(idType: ID.self)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position, anchor: .top)
            // An initial position is ignored in a new container: it must be asked once the view is there.
            .onChange(of: row, initial: true) {
                if let row, row != position.viewID(type: ID.self) { position.scrollTo(id: row, anchor: .top) }
            }
            .onChange(of: position.viewID(type: ID.self)) { _, visible in
                row = visible
            }
    }
}
