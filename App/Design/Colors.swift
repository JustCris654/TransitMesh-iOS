import Domain
import SwiftUI

/// Every colour of text has a contrast of at least 4.5:1 on the background of the panel, in light and in dark.
/// The system's secondary label has 3.4:1 in light.
extension ShapeStyle where Self == Color {
    static var panel: Color { Color(.systemBackground) }
    static var quiet: Color { Color(light: 0x5A5A61, dark: 0xABABB3) }
    static var live: Color { Color(light: 0x0B7434, dark: 0x5CD68A) }
    static var late: Color { Color(light: 0xA84300, dark: 0xFFA966) }
    static var canceled: Color { Color(light: 0xBE1E16, dark: 0xFF9A91) }
}

extension Color {
    init(_ color: LineColor) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }

    fileprivate init(light: Int, dark: Int) {
        func channels(_ hex: Int) -> UIColor {
            UIColor(
                red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
        }
        let (light, dark) = (channels(light), channels(dark))
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}
