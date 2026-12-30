import Domain
import SwiftUI

// What lies behind the rows of a `PanelList`, and the small grounds inside them.

/// Behind a row. `PanelList` joins the neighbours of one section that have the same ground into one block.
enum RowGround: Equatable {
    /// A card on the page of a line.
    case neutral
    /// A row about a line, with its text colour. `nil`: it looks neutral, because its data are old.
    case tint(Tint?)
    /// What the traveller should know: an operator alert, a failure, a gap in the data.
    case attention
    /// What the traveller must do at once: the exact colour of the line that they leave. `nil`, or a line with a grey tint:
    /// the accent colour.
    case full(Line?)
    /// Nothing: the row lies directly on the panel.
    case panel

    /// Of all the text of the row. `nil`: each part has its own.
    fileprivate var text: Color? {
        switch self {
        case .tint(let tint): tint?.text ?? .primary
        case .attention: .attentionText
        case .full: fullLine.map { Color($0.readableTextColor) } ?? .onAccent
        case .neutral, .panel: nil
        }
    }

    /// Two lines with a grey tint have the same row, and only their rails differ.
    fileprivate func looksLike(_ other: RowGround) -> Bool {
        if case (.tint(let one?), .tint(let other?)) = (self, other) { one.row == other.row } else { self == other }
    }

    /// Whose colour fills a `full` block. A white one would not stand out.
    fileprivate var fullLine: Line? {
        if case .full(let line?) = self, !line.tint.isGrey { line } else { nil }
    }
}

extension ContainerValues {
    @Entry fileprivate(set) var rowGround = RowGround.neutral
    @Entry fileprivate(set) var isRowAlone = false
}

extension EnvironmentValues {
    /// Whether the page is about one line, and has its tint.
    @Entry var isPageTinted = false
    /// Whether the row is a card on such a page: `late` and `canceled` need no label on it.
    @Entry fileprivate var isOnCard = false
    /// Whether the row is about a line, also when its data are old: the accent colour is not for it.
    @Entry fileprivate var isOnTint = false
}

extension View {
    /// The ground of a row of a `PanelList`, for one that is not `.neutral`. The last modifier of the row: the list does not
    /// see one that is inside of an `id` or of `reportsScroll`.
    ///
    /// `isAlone`: a block of its own, also next to a row with the same ground.
    func rowGround(_ ground: RowGround, isAlone: Bool = false) -> some View {
        modifier(GroundText(color: ground.text))
            .containerValue(\.rowGround, ground).containerValue(\.isRowAlone, isAlone)
    }

    /// `late` or `canceled`, for a word or a number that must stand out from the ground of its row.
    func inLabel(_ color: Color) -> some View { modifier(InLabel(color: color)) }

    /// The words of a row that can be tapped: in the accent colour, and on a tint underlined in the colour of its text.
    func asLink() -> some View { modifier(AsLink()) }

    /// The label of a button that lies on the panel, over the rows.
    func inChip() -> some View {
        font(.detail, weight: .semibold)
            // A section header makes everything in it primary.
            .foregroundStyle(.tint)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .frame(minHeight: 36)
            // A capsule, also when it has more lines.
            .background(.accentGround, in: .rect(cornerRadius: 18))
            // It is lower than a finger.
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

private struct GroundText: ViewModifier {
    let color: Color?

    func body(content: Content) -> some View {
        // Without one, links and buttons keep the accent colour.
        if let color { content.foregroundStyle(color) } else { content }
    }
}

private struct InLabel: ViewModifier {
    let color: Color
    @Environment(\.isOnCard) private var isOnCard

    func body(content: Content) -> some View {
        let text = content.font(.detail, weight: .semibold).foregroundStyle(color)
        if isOnCard {
            text
        } else {
            text.padding(.horizontal, 6).padding(.vertical, 1).background(.labelGround, in: .rect(cornerRadius: 7))
        }
    }
}

private struct AsLink: ViewModifier {
    @Environment(\.isOnTint) private var isOnTint
    /// Where the whole row is the button the system does not know that only these words look like one.
    @Environment(\.accessibilityShowButtonShapes) private var showsButtonShapes

    func body(content: Content) -> some View {
        content
            .underline(isOnTint || showsButtonShapes)
            .foregroundStyle(isOnTint ? AnyShapeStyle(HierarchicalShapeStyle.primary) : AnyShapeStyle(.tint))
    }
}

/// The list has one, and its rows the 16 points of the system: together 24, 12 of them inside a block. As insets of the rows
/// they would get lost, because a row that sets only its vertical ones gets the horizontal ones of the system.
enum PanelMargin {
    static let list: CGFloat = 8
}

/// The rows of a section as blocks, each with the ground that it asks for.
struct Blocks<Rows: View>: View {
    @ViewBuilder let rows: Rows

    var body: some View {
        // The list still makes only the rows that it shows: here it gets their ids and grounds.
        Group(subviews: rows) { rows in
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let ground = row.containerValues.rowGround
                row.modifier(
                    Block(
                        ground: ground, isFirst: index == 0 || !Self.joins(rows[index - 1], row),
                        isLast: index == rows.count - 1 || !Self.joins(row, rows[index + 1])))
            }
        }
    }

    private static func joins(_ one: Subview, _ other: Subview) -> Bool {
        let (one, other) = (one.containerValues, other.containerValues)
        return one.rowGround.looksLike(other.rowGround) && !one.isRowAlone && !other.isRowAlone
    }
}

private struct Block: ViewModifier {
    /// Between two blocks.
    private static let gap: CGFloat = 6

    let ground: RowGround
    let isFirst: Bool
    let isLast: Bool

    @Environment(\.isPageTinted) private var isPageTinted

    func body(content: Content) -> some View {
        let isBlock = ground != .panel
        content
            .environment(\.isOnCard, isPageTinted && ground == .neutral)
            .environment(\.isOnTint, isAboutLine)
            // Not a part of the insets, which some rows set by themselves.
            .padding(.top, isFirst && isBlock ? Self.gap / 2 : 0)
            .padding(.bottom, isLast && isBlock ? Self.gap / 2 : 0)
            .padding(.trailing, 2)
            .listRowInsets(.vertical, 7)
            .listRowSeparator(.hidden, edges: .top)
            .listRowSeparator(isLast || !isBlock ? .hidden : .visible, edges: .bottom)
            .listRowSeparatorTint((ground.text ?? .primary).opacity(0.18))
            .listRowBackground(
                fill.overlay { PressedRow() }
                    .clipShape(shape)
                    // Another one for other corners: a list can go on to show those that a row had with its old neighbours.
                    .id([isFirst, isLast])
                    .padding(.horizontal, 12 - PanelMargin.list)
                    .padding(.top, isFirst ? Self.gap / 2 : 0)
                    .padding(.bottom, isLast ? Self.gap / 2 : 0))
    }

    private var isAboutLine: Bool { if case .tint = ground { true } else { false } }

    private var fill: Color {
        switch ground {
        case .tint(let tint?): tint.row
        case .neutral, .tint(nil): isPageTinted ? .card : .neutralRow
        case .attention: .attentionGround
        case .full: ground.fullLine.map { Color($0.badgeColor) } ?? .accentColor
        case .panel: .clear
        }
    }

    private var shape: UnevenRoundedRectangle {
        let (top, bottom): (CGFloat, CGFloat) = (isFirst ? 18 : 0, isLast ? 18 : 0)
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
    }
}

/// Darkens the ground of a row while a finger is on it, or lightens it in dark mode.
///
/// The list highlights a row by a background of its own, which ours replaces, and tells SwiftUI nothing: a `NavigationLink` in
/// a list ignores its button style. Its cell knows. Without one, in another iOS, only the feedback is missing.
private struct PressedRow: UIViewRepresentable {
    func makeUIView(context: Context) -> Highlight {
        let view = Highlight()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: Highlight, context: Context) {}

    final class Highlight: UIView {
        private var observation: NSKeyValueObservation?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let cell = sequence(first: self as UIView, next: \.superview).lazy.compactMap { $0 as? UICollectionViewCell }.first
            observation = cell?.observe(\.isHighlighted, options: .initial) { [weak self] cell, _ in
                MainActor.assumeIsolated { self?.show(cell.isHighlighted) }
            }
        }

        private func show(_ isPressed: Bool) {
            // At once under the finger, and away with the animation of the system.
            UIView.animate(withDuration: isPressed ? 0 : 0.3) {
                self.backgroundColor = isPressed ? .label.withAlphaComponent(0.12) : .clear
            }
        }
    }
}

/// The symbol of a row that says something the traveller should know, on `.attention`.
///
/// Use it with `.rowGround(.attention)`. `exclamationmark.triangle.fill` is only for operator alerts.
struct AttentionLabel<Texts: View>: View {
    let symbol: String
    @ViewBuilder let texts: Texts

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize { label.labelStyle(StackedLabelStyle()) } else { label }
    }

    private var label: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) { texts }
        } icon: {
            Image(systemName: symbol).foregroundStyle(.attentionText)
        }
    }
}

/// With large text the system lets a label flow around its symbol, and indents the first line of each of its texts.
private struct StackedLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            configuration.icon.accessibilityHidden(true)
            configuration.title
        }
    }
}

/// The symbol of a place, a setting or an action, on a square: the names line up, whatever its width.
struct SquareLabelStyle: LabelStyle {
    /// Of the square. Another one for a row whose symbol has not the accent colour.
    var ground = Color.accentGround

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            SymbolSquare(icon: configuration.icon, ground: ground)
                // Larger it would leave too little width for a name.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            configuration.title.alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
    }
}

private struct SymbolSquare: View {
    let icon: LabelStyleConfiguration.Icon
    let ground: Color
    @ScaledMetric(relativeTo: .body) private var side = 34

    var body: some View {
        icon.foregroundStyle(.tint).frame(width: side, height: side).background(ground, in: .rect(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}

extension LabelStyle where Self == SquareLabelStyle {
    static var square: Self { SquareLabelStyle() }
}

/// The label and what it opens in one row, so that they are one block. The system makes a row of each part.
struct BlockDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureButton(configuration: configuration)
            // Again for the groups in it: they would get the style of the system, and one tap would open them all.
            if configuration.isExpanded { configuration.content.disclosureGroupStyle(self) }
        }
    }
}

/// A row for the label and one for each part that it opens, for a group with many of them: the list makes only those that it
/// shows. They join into one block when their grounds are equal.
struct RowsDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        DisclosureButton(configuration: configuration)
        if configuration.isExpanded { configuration.content }
    }
}

private struct DisclosureButton: View {
    let configuration: DisclosureGroupStyleConfiguration

    var body: some View {
        Button {
            withAnimation { configuration.isExpanded.toggle() }
        } label: {
            HStack(spacing: 8) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .rotationEffect(.degrees(configuration.isExpanded ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isExpanded ? "Aperto" : "Chiuso")
    }
}
