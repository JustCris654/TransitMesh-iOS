import Domain
import MapKit
import os

/// All the places as dots. For new places make a new one: the old one stays until the new one is on the map.
nonisolated final class PlaceDots: NSObject, MKOverlay {
    let index: PlaceIndex
    let boundingMapRect = MKMapRect.world
    let coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)

    init(_ index: PlaceIndex) {
        self.index = index
    }
}

/// Draws the dots into tiles, on the threads of MapKit.
nonisolated final class PlaceDotsRenderer: MKOverlayRenderer {
    private let index: PlaceIndex
    /// In the order of drawing: stations come last, over the others.
    private let colors: [(mode: Mode, color: CGColor)]
    private let border: CGColor

    @MainActor init(_ dots: PlaceDots, traits: UITraitCollection) {
        index = dots.index
        colors = [Mode.bus, .ferry, .tram, .rail].map { ($0, $0.mapColor.resolvedColor(with: traits).cgColor) }
        border = UIColor.mapBorder.resolvedColor(with: traits).cgColor
        super.init(overlay: dots)
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in context: CGContext) {
        let interval = MapSignposts.signposter.beginInterval("Draw dots")
        defer { MapSignposts.signposter.endInterval("Draw dots", interval) }

        // MapKit draws the tiles of a level for the zooms under it, and shrinks them down to half.
        let level = log2(Double(zoomScale) * MKMapSize.world.width / 512).rounded()
        let zoom = level - 0.5
        let point = 1 / Double(zoomScale)
        let edge = 10 * point  // a dot of the next tile can enter this one

        var centers: [Mode: [CGPoint]] = [:]
        index.forEach(in: mapRect.insetBy(dx: -edge, dy: -edge), zoom: zoom) {
            centers[$0.mode, default: []].append(self.point(for: $0.point))
        }
        for (mode, color) in colors {
            guard let centers = centers[mode] else { continue }
            let radius = Self.radius(of: mode, level: level) * point
            if mode == .rail || zoom >= MapZoom.tappable {
                let width = (zoom >= MapZoom.tappable ? 1.5 : 1) * point
                fill(centers, radius: radius + width, isSquare: mode == .rail, with: border, in: context)
            }
            fill(centers, radius: radius, isSquare: mode == .rail, with: color, in: context)
        }
    }

    /// Points on the screen at the end of the level.
    private static func radius(of mode: Mode, level: Double) -> Double {
        switch level {
        case ...11: mode == .rail ? 3.2 : 2.4
        case 12: mode == .rail ? 4 : 1.9
        case 13: mode == .rail ? 5 : 2.6
        case 14: mode == .rail ? 6 : 4.2
        default: mode == .rail ? 7.5 : 5.5
        }
    }

    private func fill(_ centers: [CGPoint], radius: Double, isSquare: Bool, with color: CGColor, in context: CGContext) {
        let path = CGMutablePath()
        for center in centers {
            let box = CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)
            if isSquare {
                path.addRoundedRect(in: box, cornerWidth: radius * 0.5, cornerHeight: radius * 0.5)
            } else {
                path.addEllipse(in: box)
            }
        }
        context.addPath(path)
        context.setFillColor(color)
        context.fillPath()
    }
}

nonisolated enum MapSignposts {
    static let signposter = OSSignposter(subsystem: "TransitMesh", category: "Map")
}
