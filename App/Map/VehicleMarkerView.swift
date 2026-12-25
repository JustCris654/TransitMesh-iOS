import Domain
import MapKit

/// A vehicle, in the colour of its line: its means and its name in a badge as in the lists, with a tip where it goes. From
/// far away, or without room, only an arrow. Touches go to the map.
final class VehicleMarkerView: MKAnnotationView {
    static let identifier = "vehicle"

    var onOpen: ((MapVehicle) -> Void)?
    /// Partly under the badge. With image views a new marker took twice the time.
    private let tip = StillLayer()
    private let badge = StillLayer()

    override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        layer.addSublayer(tip)
        layer.addSublayer(badge)
        isEnabled = false
        collisionMode = .none
        displayPriority = .required
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { nil }

    func show(_ annotation: VehicleAnnotation, traits: UITraitCollection) {
        guard let look = annotation.look else { return }
        let line = annotation.vehicle.line
        let angle = look.heading.map { $0 * .pi / 180 }
        let image =
            look.isNamed
            ? VehicleImages.badge(of: line, isOpen: look.isOpen, traits: traits)
            : VehicleImages.arrow(of: line, hasHeading: angle != nil, traits: traits)
        let tipImage = look.isNamed && angle != nil ? VehicleImages.tip(of: line, isOpen: look.isOpen, traits: traits) : nil

        // Not `bounds`: MapKit then arranges all of its views again, and an answer turns hundreds of dots into arrows.
        layer.bounds.size = image.size
        badge.show(image, at: CGPoint(x: bounds.midX, y: bounds.midY), angle: look.isNamed ? 0 : angle ?? 0)
        if let tipImage, let angle {
            let way = Self.edge(of: bounds.size, towards: angle) + tipImage.size.height * 0.2
            tip.show(tipImage, at: CGPoint(x: bounds.midX + sin(angle) * way, y: bounds.midY - cos(angle) * way), angle: angle)
        }
        tip.isHidden = tipImage == nil
        transform = look.isTouched ? CGAffineTransform(scaleX: 1.3, y: 1.3) : .identity
        alpha = look.opacity
        // Over the stops, which stand still under them.
        zPriority = look.isOpen || look.isTouched ? .max : look.isNamed ? .defaultSelected : .aboveStops
        isAccessibilityElement = look.isInReach
    }

    static func badgeSize(of line: Line, traits: UITraitCollection) -> CGSize {
        VehicleImages.badge(of: line, isOpen: false, traits: traits).size
    }

    /// From the middle of a capsule to its edge.
    private static func edge(of size: CGSize, towards angle: Double) -> Double {
        let (radius, half) = (size.height / 2, (size.width - size.height) / 2)
        let (across, up) = (abs(sin(angle)), abs(cos(angle)))
        if radius * across <= half * up { return radius / up }
        return half * across + (radius * radius - half * half * up * up).squareRoot()
    }

    /// Asked while it is read: the age goes on.
    override var accessibilityLabel: String? {
        get {
            guard let vehicle = (annotation as? VehicleAnnotation)?.vehicle else { return nil }
            return [vehicle.line.spokenName, vehicle.motion.age(at: .now, isSpoken: true)].joined(separator: ", ")
        }
        set {}
    }

    override func accessibilityActivate() -> Bool {
        guard let vehicle = (annotation as? VehicleAnnotation)?.vehicle else { return false }
        onOpen?(vehicle)
        return true
    }
}

/// Without a view a layer would go to each new value with an animation.
private nonisolated final class StillLayer: CALayer {
    override func action(forKey event: String) -> (any CAAction)? { nil }

    func show(_ image: UIImage, at middle: CGPoint, angle: Double) {
        contents = image.cgImage
        contentsScale = image.scale
        bounds.size = image.size
        position = middle
        setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }
}

extension MKAnnotationViewZPriority {
    fileprivate static let aboveStops = MKAnnotationViewZPriority(rawValue: 750)
}

/// Each one is drawn once.
private enum VehicleImages {
    private struct Key: Hashable {
        enum Part: Hashable { case badge(symbol: String, name: String?), tip, arrow, dot }

        var part: Part
        var ground: LineColor
        var ink: LineColor
        var height: Double
        var isDark: Bool

        var isBadge: Bool { if case .badge = part { true } else { false } }
    }

    private static var drawn: [Key: UIImage] = [:]

    static func badge(of line: Line, isOpen: Bool, traits: UITraitCollection) -> UIImage {
        image(.badge(symbol: line.symbol, name: line.shortLabel), of: line, height: isOpen ? 28 : 21, traits)
    }

    static func tip(of line: Line, isOpen: Bool, traits: UITraitCollection) -> UIImage {
        image(.tip, of: line, height: isOpen ? 20 : 16, traits)
    }

    static func arrow(of line: Line, hasHeading: Bool, traits: UITraitCollection) -> UIImage {
        image(hasHeading ? .arrow : .dot, of: line, height: hasHeading ? 20 : 12, traits)
    }

    /// Every size is an even number of pixels: when a marker gets another one MapKit does not place it again, and its edges
    /// must still lie on pixels to be sharp.
    private static func twoPixels(_ traits: UITraitCollection) -> Double { 2 / max(1, traits.displayScale) }

    private static func image(_ part: Key.Part, of line: Line, height: Double, _ traits: UITraitCollection) -> UIImage {
        let scaled = UIFontMetrics(forTextStyle: .caption1).scaledValue(for: height, compatibleWith: traits.forMap)
        let height = (scaled / twoPixels(traits)).rounded() * twoPixels(traits)
        let key = Key(
            part: part, ground: line.badgeColor, ink: line.readableTextColor, height: height,
            isDark: traits.userInterfaceStyle == .dark)
        if let image = drawn[key] { return image }
        // A feed can have hundreds of lines, and the traveller many cities.
        if drawn.count > 500 { drawn = [:] }
        let image = draw(key, traits)
        drawn[key] = image
        return image
    }

    private static func draw(_ key: Key, _ traits: UITraitCollection) -> UIImage {
        let height = key.height
        switch key.part {
        case .badge(let symbol, let name):
            let ink = UIColor(key.ink)
            let look = UIImage.SymbolConfiguration(pointSize: height * 0.42, weight: .semibold)
            let icon = UIImage(systemName: symbol, withConfiguration: look)?.withTintColor(ink, renderingMode: .alwaysOriginal)
            let text = name.map {
                NSAttributedString(
                    string: $0,
                    attributes: [.font: UIFont.systemFont(ofSize: height * 0.56, weight: .bold), .foregroundColor: ink])
            }
            let gap = height * 0.12
            let inside = (icon?.size.width ?? 0) + (text.map { $0.size().width + gap } ?? 0)
            let width = ((inside + height * 0.72) / twoPixels(traits)).rounded(.up) * twoPixels(traits)
            let size = CGSize(width: max(height, width), height: height)
            return UIGraphicsImageRenderer(size: size).image { _ in
                fill(UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: height / 2), key, traits)
                var x = (size.width - inside) / 2
                if let icon {
                    icon.draw(at: CGPoint(x: x, y: (height - icon.size.height) / 2))
                    x += icon.size.width + gap
                }
                if let text { text.draw(at: CGPoint(x: x, y: (height - text.size().height) / 2)) }
            }
        case .dot:
            return UIGraphicsImageRenderer(size: CGSize(width: height, height: height)).image { _ in
                fill(UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: height, height: height)), key, traits)
            }
        case .tip, .arrow:
            return UIGraphicsImageRenderer(size: CGSize(width: height, height: height)).image { _ in
                let path = UIBezierPath()
                path.move(to: CGPoint(x: height * 0.5, y: 0))
                path.addLine(to: CGPoint(x: height * 0.94, y: height))
                path.addLine(to: CGPoint(x: height * 0.5, y: height * (key.part == .tip ? 1 : 0.78)))
                path.addLine(to: CGPoint(x: height * 0.06, y: height))
                path.close()
                fill(path, key, traits)
            }
        }
    }

    /// With an edge inside of it, and a thin line around. The edge of a white line on a light map is grey, as that of a dark one
    /// on a dark map.
    private static func fill(_ path: UIBezierPath, _ key: Key, _ traits: UITraitCollection) {
        path.addClip()
        path.lineJoinStyle = .round
        UIColor(key.ground).setFill()
        path.fill()
        let isLost = key.isDark ? key.ground.contrast(with: .black) < 3 : key.ground.contrast(with: .white) < 1.6
        let edges = [
            (width: key.isBadge ? 4.0 : 3.0, color: isLost ? UIColor.systemGray : .mapBorder),
            (width: 1.0, color: .label.withAlphaComponent(0.45)),
        ]
        for edge in edges {
            edge.color.resolvedColor(with: traits).setStroke()
            path.lineWidth = edge.width
            path.stroke()
        }
    }
}
