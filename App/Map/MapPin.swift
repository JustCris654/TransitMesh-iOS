import Domain
import MapKit
import SwiftUI

/// The pin of an address or of a point, and the one that stays in the middle while the traveller moves the map under it.
final class MapPin {
    private let map: ContainedMap
    private var annotation: MKPointAnnotation?
    private var middle: UIImageView?

    private(set) var shown: Coordinate?

    init(map: ContainedMap) {
        self.map = map
    }

    func show(_ point: Coordinate?) {
        shown = point
        if let annotation { map.removeAnnotation(annotation) }
        annotation = point.map { MKPointAnnotation(coordinate: $0.location) }
        if let annotation { map.addAnnotation(annotation) }
    }

    func view(for annotation: MKAnnotation) -> MKAnnotationView {
        let view = MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: nil)
        view.markerTintColor = .tintColor
        view.glyphTintColor = UIColor(.onAccent)
        view.displayPriority = .required
        view.zPriority = .max
        // The page says all of it.
        view.isAccessibilityElement = false
        return view
    }

    /// The margins of the map are what covers it: its middle is what the traveller sees as the middle.
    var isInTheMiddle = false {
        didSet {
            guard isInTheMiddle != oldValue else { return }
            middle?.removeFromSuperview()
            guard isInTheMiddle else { return }
            let look = UIImage.SymbolConfiguration(textStyle: .largeTitle, scale: .large)
            let view = UIImageView(image: UIImage(systemName: "mappin", withConfiguration: look))
            view.translatesAutoresizingMaskIntoConstraints = false
            map.addSubview(view)
            NSLayoutConstraint.activate([
                view.centerXAnchor.constraint(equalTo: map.layoutMarginsGuide.centerXAnchor),
                view.bottomAnchor.constraint(equalTo: map.layoutMarginsGuide.centerYAnchor),
            ])
            middle = view
        }
    }
}
