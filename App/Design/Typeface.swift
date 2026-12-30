import SwiftUI

/// The texts of the app, by what they are: the only place with a size. The table "Text" in `docs/design.md`.
///
///     Text(direction).font(.direction)
///     Text(name).font(.row, weight: .bold)
///
/// For a part of a `Text`, which has no environment of its own: `Text(minutes).font(typeface[.minutes])` with
/// `@Environment(\.typeface)`.
nonisolated enum TextRole: CaseIterable {
    /// To a departure, with `minutesUnit` for "min".
    case minutes, minutesUnit
    /// From when to when a journey of the list goes.
    case journeyClock
    /// Of a departure. Also a stop of a journey, with its clock time.
    case direction
    case badge
    case sectionTitle
    /// Any other text of a row.
    case row
    /// Smaller, under or next to the others.
    case detail
    /// Of the live guidance. `actNow`: when the traveller must do it at once.
    case instruction, actNow
    /// In the instruction.
    case figure
    /// The name of the stop where the traveller must get off now.
    case getOff

    fileprivate var size: CGFloat {
        switch self {
        case .minutes, .instruction: 26
        case .journeyClock: 23
        case .direction: 19
        case .minutesUnit, .badge, .sectionTitle, .row: 17
        case .detail: 15
        case .actNow: 32
        case .figure: 40
        case .getOff: 48
        }
    }

    fileprivate var weight: Font.Weight {
        switch self {
        case .row, .detail: .regular
        case .direction, .minutesUnit: .semibold
        case .minutes, .journeyClock, .badge, .sectionTitle, .instruction, .actNow: .bold
        case .figure, .getOff: .heavy
        }
    }

    /// The text of the system that it grows with.
    fileprivate var style: Font.TextStyle {
        switch self {
        case .minutes, .minutesUnit, .journeyClock, .instruction: .title2
        case .direction, .sectionTitle: .headline
        case .badge, .row: .body
        case .detail: .subheadline
        case .actNow, .figure, .getOff: .largeTitle
        }
    }
}

/// Figtree, as the settings of the traveller and the width of the panel want it.
nonisolated struct Typeface: Hashable {
    /// "Bold Text". A font of our own does not follow it by itself.
    var isBold = false
    /// In the column of a phone on its side, where a long name would take three lines.
    var isNarrow = false

    private static let name = "Figtree"

    /// `weight` `nil`: that of the role.
    subscript(role: TextRole, weight: Font.Weight? = nil) -> Font {
        let weight = weight ?? role.weight
        return .custom(Self.name, size: role == .detail && isNarrow ? 13 : role.size, relativeTo: role.style)
            .weight(isBold ? weight.heavier : weight)
            .monospacedDigit()
    }

    /// For UIKit, at the standard size of the text.
    @MainActor static func uiFont(_ role: TextRole) -> UIFont {
        let weight = UIAccessibility.isBoldTextEnabled ? role.weight.heavier : role.weight
        let digits: [UIFontDescriptor.FeatureKey: Int] = [
            .type: kNumberSpacingType, .selector: kMonospacedNumbersSelector,
        ]
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "\(name)-\(weight.instance)", .featureSettings: [digits],
        ])
        return UIFont(descriptor: descriptor, size: role.size)
    }

    /// Of the pages, in the bar of the system. A bar that is there already keeps its own until the app starts again.
    @MainActor static func setTitles() {
        UINavigationBar.appearance().titleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: uiFont(.sectionTitle))
        ]
    }
}

nonisolated extension Font.Weight {
    fileprivate var heavier: Font.Weight {
        switch self {
        case .regular: .medium
        case .medium: .semibold
        case .semibold: .bold
        case .bold: .heavy
        default: .black
        }
    }

    /// Its name in the file of the font.
    fileprivate var instance: String {
        switch self {
        case .regular: "Regular"
        case .medium: "Medium"
        case .semibold: "SemiBold"
        case .bold: "Bold"
        case .heavy: "ExtraBold"
        default: "Black"
        }
    }
}

extension EnvironmentValues {
    /// Whether the panel is the narrow column of a phone on its side.
    @Entry var isPanelNarrow = false

    var typeface: Typeface { Typeface(isBold: legibilityWeight == .bold, isNarrow: isPanelNarrow) }
}

extension View {
    /// `weight` `nil`: that of the role. Not `fontWeight`, which would not follow "Bold Text".
    func font(_ role: TextRole, weight: Font.Weight? = nil) -> some View {
        modifier(InTypeface(role: role, weight: weight))
    }
}

private struct InTypeface: ViewModifier {
    let role: TextRole
    let weight: Font.Weight?
    @Environment(\.typeface) private var typeface

    func body(content: Content) -> some View { content.font(typeface[role, weight]) }
}
