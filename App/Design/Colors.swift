import Domain
import SwiftUI

/// All that is not about a line. `docs/design.md` has their contrasts.
extension ShapeStyle where Self == Color {
    /// Only for what has a meaning, always with a word or a symbol. On the ground of a row in a label: see `inLabel(_:)`.
    static var late: Color { Color(light: 0xA84300, dark: 0xFFA966, strongLight: 0x7D3200, strongDark: 0xFFC08F) }
    static var canceled: Color { Color(light: 0xBE1E16, dark: 0xFF9A91, strongLight: 0x8E140E, strongDark: 0xFFB8B2) }
    /// For what can be skipped, and for what is over. Not `.secondary`: that is a part of the style around it, so it has
    /// 3.5:1 to 4:1, does not always follow "Increase contrast", is a pale blue in a link, and two of them add up.
    static var quiet: Color { Color(light: 0x666669, dark: 0xAEAEB2, strongLight: 0x48484A, strongDark: 0xC7C7CC) }

    /// On the accent colour.
    static var onAccent: Color { Color(light: 0xFFFFFF, dark: 0x06282A) }
    static var accentGround: Color { Color(light: 0xDCEBE9, dark: 0x1D3D3F) }
    static var attentionGround: Color { Color(light: 0xFCECD0, dark: 0x46340F) }
    static var attentionText: Color { Color(light: 0x5B3700, dark: 0xFBDFAE) }

    /// The ground of a neutral page.
    static var panel: Color { Color(light: 0xFFFFFF, dark: 0x151A1B) }
    /// A row on a neutral page.
    static var neutralRow: Color { Color(light: 0xF2F0EB, dark: 0x262C2D) }
    /// A row that is not about the line, on the page of a line.
    static var card: Color { Color(light: 0xFFFFFF, dark: 0x262C2D) }
    static var labelGround: Color { Color(light: 0xFFFFFF, dark: 0x121616) }
}

/// The colours of what is about a line, see `LineTint`. They follow light and dark mode.
struct Tint: Equatable {
    /// Behind a row, with `text` on it.
    let row: Color
    /// Behind a page.
    let page: Color
    let text: Color
    /// Of the line that connects the stops.
    let rail: Color
    /// The exact colour of the line does not stand out as a block.
    let isGrey: Bool

    /// Made once for each colour: a list draws hundreds of rows of a few lines.
    static func of(_ color: LineColor) -> Tint {
        if let tint = made[color] { return tint }
        let tint = Tint(LineTint(color))
        made[color] = tint
        return tint
    }

    private static var made: [LineColor: Tint] = [:]
    /// All lines without a colour have one row, and rows are neighbours when their colours are equal: those of UIKit are
    /// only when they are the same object.
    private static var colors: [[LineColor]: Color] = [:]

    private init(_ tint: LineTint) {
        func color(_ shade: KeyPath<LineTint.Shades, LineColor>) -> Color {
            let pair = [tint.light[keyPath: shade], tint.dark[keyPath: shade]]
            if let color = Self.colors[pair] { return color }
            let color = Color(light: UIColor(Color(pair[0])), dark: UIColor(Color(pair[1])))
            Self.colors[pair] = color
            return color
        }
        (row, page, text, rail) = (color(\.row), color(\.page), color(\.text), color(\.rail))
        isGrey = tint.isGrey
    }
}

extension Line {
    var tint: Tint { .of(badgeColor) }
}

extension Color {
    /// Of the line between the stops that the vehicle has left. It has 3:1 on every tint.
    static let railBehind = Color(light: 0x7F7F84, dark: 0x828287)

    init(_ color: LineColor) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }

    /// The strong ones with "Increase contrast". Without them the pair is strong enough.
    fileprivate init(light: Int, dark: Int, strongLight: Int? = nil, strongDark: Int? = nil) {
        func color(_ hex: Int) -> UIColor {
            UIColor(
                red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(
            light: color(light), dark: color(dark), strongLight: strongLight.map(color), strongDark: strongDark.map(color))
    }

    fileprivate init(light: UIColor, dark: UIColor, strongLight: UIColor? = nil, strongDark: UIColor? = nil) {
        self.init(
            // Not of the main actor: while SwiftUI animates, it asks for the colour from another thread, and the app would stop.
            uiColor: UIColor { @Sendable traits in
                let isStrong = traits.accessibilityContrast == .high
                return traits.userInterfaceStyle == .dark
                    ? isStrong ? strongDark ?? dark : dark : isStrong ? strongLight ?? light : light
            })
    }
}
