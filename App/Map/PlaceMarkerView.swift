import Domain
import MapKit
import SwiftUI

/// The icon of a place with its name. Touches go to the map, which knows also the places without a view.
final class PlaceMarkerView: MKAnnotationView {
    enum NameSide: CaseIterable {
        case below, right, left

        func frame(of size: CGSize, beside icon: CGRect) -> CGRect {
            let origin =
                switch self {
                case .below: CGPoint(x: icon.midX - size.width / 2, y: icon.maxY)
                case .right: CGPoint(x: icon.maxX, y: icon.midY - size.height / 2)
                case .left: CGPoint(x: icon.minX - size.width, y: icon.midY - size.height / 2)
                }
            return CGRect(origin: origin, size: size)
        }
    }

    static let identifier = "place"

    var onOpen: ((Place) -> Void)?
    private var name: NameLabel?

    static func side(_ annotation: PlaceAnnotation, traits: UITraitCollection) -> Double {
        let side = annotation.isHighlighted ? 38.0 : annotation.place.mode == .rail ? 28 : 24
        return UIFontMetrics(forTextStyle: .caption1).scaledValue(for: side, compatibleWith: traits.forMap).rounded()
    }

    func show(_ annotation: PlaceAnnotation, traits: UITraitCollection) {
        let place = annotation.place
        image = MarkerImages.icon(
            place.mode, side: Self.side(annotation, traits: traits), isHighlighted: annotation.isHighlighted, traits: traits)
        collisionMode = .none
        displayPriority = .required
        zPriority = annotation.isHighlighted ? .max : place.mode == .rail ? .defaultSelected : .defaultUnselected
        isEnabled = false

        accessibilityTraits = annotation.isHighlighted ? [.button, .selected] : .button
        let modes = Mode.transit.filter(place.place.modes.contains).map(\.mapName)
        accessibilityLabel = ([place.place.name] + modes).joined(separator: ", ")

        name?.removeFromSuperview()
        name = nil
        showName(of: annotation, traits: traits)
    }

    /// `traits`: those of the map. A view that is used again still has the old ones after a change of the text size.
    func showName(of annotation: PlaceAnnotation, traits: UITraitCollection) {
        guard let side = annotation.nameSide else {
            name?.isHidden = true
            return
        }
        let label = name ?? NameLabel(annotation.place.place.name, traits: traits)
        if name == nil {
            name = label
            addSubview(label)
        }
        label.isHidden = false
        label.frame = side.frame(of: label.bounds.size, beside: bounds)
    }

    /// From the finger to the icon, which takes at least 44 points. On the name it is 0. `nil`: too far.
    func distance(from finger: CGPoint) -> Double? {
        if let name, !name.isHidden, name.frame.contains(finger) { return 0 }
        let distance = hypot(finger.x - bounds.midX, finger.y - bounds.midY)
        return distance <= max(22, bounds.width / 2) ? distance : nil
    }

    override func accessibilityActivate() -> Bool {
        guard let place = (annotation as? PlaceAnnotation)?.place.place else { return false }
        onOpen?(place)
        return true
    }
}

/// Text with an edge in the colour of the map, readable over streets.
final class NameLabel: UIView {
    private static let edge = 2.0

    private let text: NSAttributedString
    private let edgeText: NSAttributedString

    init(_ name: String, traits: UITraitCollection) {
        var attributes = Self.attributes(traits)
        attributes[.foregroundColor] = UIColor.label
        text = NSAttributedString(string: name, attributes: attributes)
        attributes[.strokeColor] = UIColor.mapBorder
        attributes[.foregroundColor] = UIColor.mapBorder
        attributes[.strokeWidth] = 26
        edgeText = NSAttributedString(string: name, attributes: attributes)
        super.init(frame: CGRect(origin: .zero, size: Self.size(of: name, traits: traits)))
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    static func size(of name: String, traits: UITraitCollection) -> CGSize {
        let attributes = attributes(traits)
        let font = attributes[.font] as? UIFont ?? .preferredFont(forTextStyle: .caption1)
        let limit = CGSize(width: font.pointSize * 11, height: (font.lineHeight * 2).rounded(.up))
        let size = (name as NSString).boundingRect(
            with: limit, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil
        ).size
        return CGSize(
            width: size.width.rounded(.up) + 2 * edge, height: min(size.height, limit.height).rounded(.up) + 2 * edge)
    }

    private static func attributes(_ traits: UITraitCollection) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let size = UIFont.preferredFont(forTextStyle: .caption1, compatibleWith: traits.forMap).pointSize
        return [.font: UIFont.systemFont(ofSize: size, weight: .semibold), .paragraphStyle: style]
    }

    override func draw(_ rect: CGRect) {
        let box = bounds.insetBy(dx: Self.edge, dy: Self.edge)
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        edgeText.draw(with: box, options: options, context: nil)
        text.draw(with: box, options: options, context: nil)
    }
}

/// Each icon is drawn once.
private enum MarkerImages {
    private struct Key: Hashable {
        var mode: Mode
        var side: Double
        var isHighlighted: Bool
        var look: MarkerLook
    }

    private static var drawn: [Key: UIImage] = [:]

    static func icon(_ mode: Mode, side: Double, isHighlighted: Bool, traits: UITraitCollection) -> UIImage {
        let key = Key(mode: mode, side: side, isHighlighted: isHighlighted, look: MarkerLook(traits))
        if let image = drawn[key] { return image }
        let border = UIColor.mapBorder.resolvedColor(with: traits)
        let color = UIColor(resource: .accent).resolvedColor(with: traits)
        let size = CGSize(width: side, height: side)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            func fill(inset: Double, _ color: UIColor) {
                let box = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
                let corner = mode == .rail ? box.width * 0.28 : box.width / 2
                color.setFill()
                UIBezierPath(roundedRect: box, cornerRadius: corner).fill()
            }
            // The open place has a ring of its own colour around the border.
            if isHighlighted { fill(inset: 0, color) }
            fill(inset: isHighlighted ? 2 : 0, border)
            fill(inset: isHighlighted ? 4.5 : 1.5, color)
            let configuration = UIImage.SymbolConfiguration(pointSize: side * (isHighlighted ? 0.42 : 0.46), weight: .semibold)
            guard let symbol = UIImage(systemName: mode.mapSymbol, withConfiguration: configuration) else { return }
            symbol.withTintColor(UIColor(.onAccent).resolvedColor(with: traits), renderingMode: .alwaysOriginal)
                .draw(at: CGPoint(x: (side - symbol.size.width) / 2, y: (side - symbol.size.height) / 2))
        }
        drawn[key] = image
        return image
    }
}

extension UITraitCollection {
    /// On the map text grows up to a point, or it would cover the streets. The panel has the same names at full size.
    var forMap: UITraitCollection {
        modifyingTraits { $0.preferredContentSizeCategory = min(preferredContentSizeCategory, .accessibilityMedium) }
    }
}
