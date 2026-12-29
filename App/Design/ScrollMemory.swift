import SwiftUI

/// Where a `PanelList` is, kept by the model of its page: it outlives the list when the phone is turned.
///
/// Not observed: it changes with each row that scrolls by, and would make the whole page again.
final class ScrollMemory<ID: Hashable> {
    /// The first visible row.
    fileprivate var first: ID?
    fileprivate var isAtTop = true
    /// Where `first` stays when the rows above it change.
    fileprivate var anchor = UnitPoint.top

    /// `row`: where to open the list, `nil` for its top.
    init(opensAt row: ID? = nil) {
        first = row
        isAtTop = row == nil
    }

    /// `nil` at the top.
    var firstVisible: ID? { isAtTop ? nil : first }

    /// To call together with rows that the traveller has asked for above `row`, the first one. Who still looks at it sees
    /// them over it, and not in its place.
    func addsRows(above row: ID) {
        guard isAtTop || first == nil || first == row else { return }
        (first, isAtTop, anchor) = (row, false, .center)
    }
}

extension EnvironmentValues {
    /// Where the visible part of a `PanelList` starts on the screen: under the bar.
    @Entry var listTop: CGFloat = 0
}

extension View {
    /// Opens a `PanelList` where `memory` says, as soon as it has rows, and keeps the first visible row in its place when
    /// the rows above it change. At its top the list shows what comes first. Every row must have `reportsScroll`.
    ///
    /// `scrollPosition` is only for a scroll view: on a list it does nothing.
    func remembersScroll<ID: Hashable>(_ memory: ScrollMemory<ID>, rows: [ID]) -> some View {
        modifier(RemembersScroll(memory: memory, rows: rows))
    }

    func reportsScroll<ID: Hashable>(_ id: ID, to memory: ScrollMemory<ID>) -> some View {
        self.id(id).modifier(ReportsScroll(id: id, memory: memory))
    }
}

private struct RemembersScroll<ID: Hashable>: ViewModifier {
    let memory: ScrollMemory<ID>
    let rows: [ID]

    @State private var movement = Movement()

    func body(content: Content) -> some View {
        ScrollViewReader { list in
            content
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.contentOffset.y + $0.contentInsets.top
                } action: { _, offset in
                    movement.add()
                    // A new list is at its top until it has opened where `memory` says.
                    if movement.hasOpened, memory.isAtTop != (offset < 1) { memory.isAtTop.toggle() }
                }
                // A new list in a sheet is as high as the screen, and gets its height a moment later: before that, a row near the
                // end does not go up to the top.
                .onScrollGeometryChange(for: CGFloat.self) {
                    $0.containerSize.height
                } action: { _, _ in
                    movement.openAgain?()
                }
                .onChange(of: rows, initial: true) { old, new in
                    guard !new.isEmpty else { return }
                    defer { (movement.hasOpened, memory.anchor) = (true, .top) }
                    guard !memory.isAtTop, let first = memory.first else { return }
                    guard movement.hasOpened else {
                        let open = { list.scrollTo(first, anchor: .top) }
                        movement.openAgain = open
                        Task {
                            try? await Task.sleep(for: .seconds(1))
                            movement.openAgain = nil
                        }
                        return open()
                    }
                    // Under a moving finger a jump would be worse.
                    guard !movement.isGoingOn, let index = old.firstIndex(of: first) else { return }
                    let kept = Set(new)
                    if let row = old[index...].first(where: kept.contains), new.firstIndex(of: row) != index {
                        let anchor = memory.anchor
                        list.scrollTo(row, anchor: anchor)
                        // Rows of another section come only now, and would push it away again.
                        Task { list.scrollTo(row, anchor: anchor) }
                    }
                }
        }
    }
}

/// A list does not tell the phases of its scroll. A finger moves it at each frame, a change of the rows once or twice.
/// Not observed, because it changes so often.
private final class Movement {
    var hasOpened = false
    /// Goes to the row where the list opens. Only until the list has its height.
    var openAgain: (() -> Void)?
    private var last = ContinuousClock.now
    private var frames = 0

    func add() {
        frames = last.duration(to: .now) < .milliseconds(50) ? frames + 1 : 0
        last = .now
    }

    var isGoingOn: Bool { frames > 3 && last.duration(to: .now) < .milliseconds(300) }
}

private struct ReportsScroll<ID: Hashable>: ViewModifier {
    let id: ID
    let memory: ScrollMemory<ID>
    @Environment(\.listTop) private var top

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { [top] proxy in
            // A list has no `.scrollView` space either.
            let frame = proxy.frame(in: .global)
            // Half a row is enough to be the first: a list that opens at a row stops a little before or after it.
            return frame.minY <= top + frame.height / 2 && frame.maxY > top + frame.height / 2
        } action: { isFirst in
            if isFirst { memory.first = id }
        }
    }
}
