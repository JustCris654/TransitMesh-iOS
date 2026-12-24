import Domain
import SwiftUI

/// Only for what has a meaning, and one grey. Everything else is `.primary` or the tint.
///
/// Each one has at least 4.5:1 on the rows and on the grey behind them, in light and in dark, and 7:1 with "Increase contrast".
extension ShapeStyle where Self == Color {
    static var live: Color { Color(light: 0x0B7434, dark: 0x5CD68A, strongLight: 0x07522A, strongDark: 0x7DEBA6) }
    static var late: Color { Color(light: 0xA84300, dark: 0xFFA966, strongLight: 0x7D3200, strongDark: 0xFFC08F) }
    /// For what can be skipped, and for what is over. Not `.secondary`: that is a part of the style around it, so it has
    /// 3.5:1 to 4:1, does not always follow "Increase contrast", is a pale blue in a link, and two of them add up.
    static var quiet: Color { Color(light: 0x666669, dark: 0xAEAEB2, strongLight: 0x48484A, strongDark: 0xC7C7CC) }
    static var canceled: Color { Color(light: 0xBE1E16, dark: 0xFF9A91, strongLight: 0x8E140E, strongDark: 0xFFB8B2) }
}

extension Color {
    init(_ color: LineColor) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }

    fileprivate init(light: Int, dark: Int, strongLight: Int, strongDark: Int) {
        func color(_ hex: Int) -> UIColor {
            UIColor(
                red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
        }
        let (normal, strong) = ((color(light), color(dark)), (color(strongLight), color(strongDark)))
        self.init(
            uiColor: UIColor { traits in
                let pair = traits.accessibilityContrast == .high ? strong : normal
                return traits.userInterfaceStyle == .dark ? pair.1 : pair.0
            })
    }
}
