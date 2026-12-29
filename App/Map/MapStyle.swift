import Domain
import UIKit

extension Mode {
    /// The same as in the badge of a line.
    var mapSymbol: String {
        switch self {
        case .rail: "train.side.front.car"
        case .tram: "tram.fill"
        case .ferry: "ferry.fill"
        default: "bus.fill"
        }
    }

    var mapName: String {
        switch self {
        case .rail: String(localized: "treno o metro")
        case .tram: String(localized: "tram")
        case .ferry: String(localized: "battello")
        default: String(localized: "bus")
        }
    }
}

extension [Mode] {
    /// The means that gives the icon: the one for which people would look for a place that has all these.
    nonisolated var main: Mode {
        [Mode.rail, .tram, .ferry].first(where: contains) ?? .bus
    }
}

extension UIColor {
    /// The border of what lies on the map.
    static let mapBorder = UIColor(light: 0xFFFFFF, dark: 0x1C1C1E)
    /// A stop seen from far away. Other colours belong to the lines.
    static let mapDot = UIColor(light: 0x57534D, dark: 0xC9C5BE)

    convenience init(light: UInt32, dark: UInt32) {
        self.init { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
    }

    private convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}

/// The settings that change how a marker is drawn. An image has fixed colours, so there is one for each of them.
struct MarkerLook: Hashable {
    let isDark: Bool
    let isStrong: Bool
    let isBold: Bool

    init(_ traits: UITraitCollection) {
        isDark = traits.userInterfaceStyle == .dark
        isStrong = traits.accessibilityContrast == .high
        isBold = traits.legibilityWeight == .bold
    }
}
