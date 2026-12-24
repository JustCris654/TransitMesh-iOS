import Domain
import MapKit
import SwiftUI

/// The shared vehicles and their stations, each point of the map once. None while the layer is off or the map is far.
final class SharedMarkers {
    private let map: ContainedMap
    private var shown: [SharedAnnotation] = []
    /// Where `shown` comes from.
    private var all: SharedSpot?
    private var level: Double?
    private var joining: Task<Void, Never>?
    /// Told when others appear.
    var onChange: (() -> Void)?

    var isFaded = false {
        didSet { if isFaded != oldValue { shown.forEach(update) } }
    }
    /// Touched, while a second tap could still make it a zoom.
    var touched: SharedSpot? {
        didSet { if touched != oldValue { shown.forEach(update) } }
    }
    /// VoiceOver gets those in this area.
    var reach = MKMapRect.null {
        didSet { shown.forEach(update) }
    }

    init(map: ContainedMap) {
        self.map = map
        map.register(SharedMarkerView.self, forAnnotationViewWithReuseIdentifier: SharedMarkerView.identifier)
    }

    /// What is joined changes twice for each level of the zoom.
    func show(_ new: SharedSpot?, zoom: Double) {
        let level = (zoom * 2).rounded(.down) / 2
        guard new != all || (new != nil && level != self.level) else { return }
        (all, self.level) = (new, level)
        joining?.cancel()
        joining = Task {
            let spots = if let new { await SharedSpot.spots(of: new, zoom: level) } else { [SharedSpot]() }
            if !Task.isCancelled { replace(with: spots) }
        }
    }

    /// Those that are still there stay: nothing blinks, and VoiceOver goes on where it is.
    private func replace(with spots: [SharedSpot]) {
        let old = Set(shown)
        var left = Dictionary(shown.map { ($0.spot.id, $0) }) { first, _ in first }
        shown = spots.map { spot in
            guard let known = left.removeValue(forKey: spot.id) else { return SharedAnnotation(spot) }
            if known.spot != spot { known.spot = spot }
            (map.view(for: known) as? SharedMarkerView)?.show(spot, traits: map.traitCollection)
            update(known)
            return known
        }
        map.addAnnotations(shown.filter { !old.contains($0) })
        map.removeAnnotations(Array(left.values))
        onChange?()
    }

    var boxes: [(point: MKMapPoint, size: CGSize)] {
        shown.map { ($0.spot.point, SharedMarkerView.image(of: $0.spot, traits: map.traitCollection).size) }
    }

    /// After a change of the colours or of the text size.
    func redraw() {
        map.removeAnnotations(shown)
        map.addAnnotations(shown)
    }

    func view(for annotation: SharedAnnotation, onOpen: @escaping (SharedSpot) -> Void) -> SharedMarkerView? {
        let view = map.dequeueReusableAnnotationView(withIdentifier: SharedMarkerView.identifier, for: annotation)
        guard let view = view as? SharedMarkerView else { return nil }
        view.onOpen = onOpen
        view.show(annotation.spot, traits: map.traitCollection)
        update(annotation, view: view)
        return view
    }

    private func update(_ annotation: SharedAnnotation) {
        if let view = map.view(for: annotation) { update(annotation, view: view) }
    }

    private func update(_ annotation: SharedAnnotation, view: MKAnnotationView) {
        view.alpha = isFaded ? 0.4 : 1
        view.transform = annotation.spot == touched ? CGAffineTransform(scaleX: 1.3, y: 1.3) : .identity
        view.isAccessibilityElement = reach.contains(annotation.spot.point)
    }

    func hit(by finger: CGPoint) -> (spot: SharedSpot, hit: MarkerHit)? {
        shown.compactMap { annotation in map.hit(annotation, by: finger).map { (annotation.spot, $0) } }.min { $0.1 < $1.1 }
    }

    /// How many can be rented in sight, for VoiceOver.
    func count(in area: MKMapRect) -> Int {
        shown.filter { area.contains($0.spot.point) }.flatMap(\.spot.available).map(\.count).reduce(0, +)
    }
}

final class SharedAnnotation: NSObject, MKAnnotation {
    var spot: SharedSpot
    let coordinate: CLLocationCoordinate2D

    init(_ spot: SharedSpot) {
        self.spot = spot
        coordinate = spot.point.coordinate
    }
}

/// The kind, and how many there are when it is not one vehicle. Dark on light, the contrary of a stop. Touches go to the map.
final class SharedMarkerView: MKAnnotationView {
    static let identifier = "shared"

    private struct Look: Hashable {
        var symbol: String
        var count: Int?
        var height: Double
        var isDark: Bool
    }

    private static var drawn: [Look: UIImage] = [:]

    var onOpen: ((SharedSpot) -> Void)?

    static func image(of spot: SharedSpot, traits: UITraitCollection) -> UIImage {
        let available = spot.available
        let count = available.map(\.count).reduce(0, +)
        let look = Look(
            symbol: (available.first?.mode ?? .bicycle).vehicleSymbol, count: spot.stations.isEmpty && count == 1 ? nil : count,
            height: UIFontMetrics(forTextStyle: .caption1).scaledValue(for: 24, compatibleWith: traits.forMap).rounded(),
            isDark: traits.userInterfaceStyle == .dark)
        if let image = drawn[look] { return image }
        let image = draw(look, traits: traits)
        drawn[look] = image
        return image
    }

    func show(_ spot: SharedSpot, traits: UITraitCollection) {
        transform = .identity
        image = Self.image(of: spot, traits: traits)
        isEnabled = false
        collisionMode = .none
        displayPriority = .required
        zPriority = .defaultUnselected
        accessibilityTraits = .button
        accessibilityLabel = spot.spoken
    }

    override func accessibilityActivate() -> Bool {
        guard let spot = (annotation as? SharedAnnotation)?.spot else { return false }
        onOpen?(spot)
        return true
    }

    private static func draw(_ look: Look, traits: UITraitCollection) -> UIImage {
        let ground = UIColor.mapBorder.resolvedColor(with: traits)
        // Grey where there is nothing to rent.
        let ink = (look.count == 0 ? UIColor(.quiet) : .label).resolvedColor(with: traits)
        let height = look.height
        let symbol = UIImage(
            systemName: look.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: height * 0.46, weight: .semibold))?
            .withTintColor(ink, renderingMode: .alwaysOriginal)
        let number = look.count.map {
            NSAttributedString(
                string: "\($0)",
                attributes: [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: height * 0.52, weight: .bold), .foregroundColor: ink,
                ])
        }
        let gap = height * 0.12
        let inside = (symbol?.size.width ?? 0) + (number.map { $0.size().width + gap } ?? 0)
        let size = CGSize(width: max(height, (inside + height * 0.6).rounded(.up)), height: height)
        return UIGraphicsImageRenderer(size: size).image { _ in
            for (inset, color) in [(0, ink), (1.5, ground)] {
                let box = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
                color.setFill()
                UIBezierPath(roundedRect: box, cornerRadius: box.height / 2).fill()
            }
            let x = (size.width - inside) / 2
            symbol?.draw(at: CGPoint(x: x, y: (height - (symbol?.size.height ?? 0)) / 2))
            number?.draw(at: CGPoint(x: x + (symbol?.size.width ?? 0) + gap, y: (height - (number?.size().height ?? 0)) / 2))
        }
    }
}
