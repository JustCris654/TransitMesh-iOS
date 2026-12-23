import Domain
import UIKit

extension Mode {
    /// The colour of a means on the map. Never the only difference: the icon says it too, and stations are square.
    var mapColor: UIColor {
        switch self {
        case .rail: UIColor(light: 0xB0184B, dark: 0xFF7FA6)
        case .tram: UIColor(light: 0x00756A, dark: 0x4FC3B4)
        case .ferry: UIColor(light: 0x6A45B8, dark: 0xB9A1FF)
        default: UIColor(light: 0x1C5FB8, dark: 0x79B1F7)
        }
    }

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
    /// The border of what lies on the map, and the icons on a coloured ground.
    static let mapBorder = UIColor(light: 0xFFFFFF, dark: 0x1C1C1E)

    convenience init(light: UInt32, dark: UInt32) {
        self.init { UIColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
    }

    private convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}
