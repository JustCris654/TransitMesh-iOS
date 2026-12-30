import Foundation

/// The colours of everything about a line, calculated from its colour in the feed: `docs/design.md`, "Tints".
///
/// In OKLCH equal lightness also looks equal: no line stands out more than another, and one rule for the text fits them all.
public struct LineTint: Hashable, Sendable {
    public struct Shades: Hashable, Sendable {
        /// Behind a row about the line.
        public let row: LineColor
        /// Behind a page about the line.
        public let page: LineColor
        /// Of all text and symbols on `row`.
        public let text: LineColor
        /// Of the line that connects the stops.
        public let rail: LineColor
    }

    /// The feed has no hue for it, only white, grey or black.
    public let isGrey: Bool
    public let light: Shades
    public let dark: Shades

    public init(_ color: LineColor) {
        var feed = LCH(color)
        // White, grey and black have no hue to keep: a warm grey.
        isGrey = feed.chroma < 0.035
        if isGrey { (feed.chroma, feed.hue) = (0.02, 69 * .pi / 180) }
        let share = min(feed.chroma / 0.12, 1)
        func shade(_ lightness: Double, _ chroma: Double) -> LineColor {
            LCH(lightness: lightness, chroma: chroma * share, hue: feed.hue).color
        }
        func rail(_ lightness: Double, _ chroma: Double) -> LineColor {
            LCH(lightness: lightness, chroma: chroma, hue: feed.hue).color
        }
        light = Shades(
            row: shade(0.934, 0.040), page: shade(0.965, 0.022), text: shade(0.33, 0.085),
            rail: rail(min(feed.lightness, 0.56), feed.chroma))
        dark = Shades(
            row: shade(0.315, 0.055), page: shade(0.215, 0.026), text: shade(0.94, 0.032),
            rail: rail(min(max(feed.lightness, 0.68), 0.82), min(feed.chroma, 0.15)))
    }
}

/// A colour in OKLCH: https://www.w3.org/TR/css-color-4/#ok-lab
private struct LCH {
    var lightness: Double
    var chroma: Double
    var hue: Double

    init(lightness: Double, chroma: Double, hue: Double) {
        (self.lightness, self.chroma, self.hue) = (lightness, chroma, hue)
    }

    init(_ color: LineColor) {
        let (red, green, blue) = color.linear
        let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        self.init(
            lightness: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, chroma: hypot(a, b), hue: atan2(b, a))
    }

    /// Clipped to sRGB.
    var color: LineColor {
        let (a, b) = (chroma * cos(hue), chroma * sin(hue))
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        func channel(_ linear: Double) -> UInt8 {
            let value = min(max(linear, 0), 1)
            return UInt8((255 * (value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055)).rounded())
        }
        return LineColor(
            red: channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            green: channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            blue: channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }
}
