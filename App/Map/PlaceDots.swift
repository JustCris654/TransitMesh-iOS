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
    private let color: CGColor
    private let border: CGColor

    @MainActor init(_ dots: PlaceDots, traits: UITraitCollection) {
        index = dots.index
        color = UIColor.mapDot.resolvedColor(with: traits).cgColor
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

        var stops: [CGPoint] = []
        var stations: [CGPoint] = []
        index.forEach(in: mapRect.insetBy(dx: -edge, dy: -edge), zoom: zoom) {
            let center = self.point(for: $0.point)
            if $0.mode == .rail { stations.append(center) } else { stops.append(center) }
        }
        let isNear = zoom >= MapZoom.tappable
        // Stations last, over the others.
        for (centers, isStation) in [(stops, false), (stations, true)] where !centers.isEmpty {
            let radius = Self.radius(isStation: isStation, level: level) * point
            if isStation || isNear {
                fill(centers, radius: radius + (isNear ? 1.5 : 1) * point, isSquare: isStation, with: border, in: context)
            }
            fill(centers, radius: radius, isSquare: isStation, with: color, in: context)
            // A ring, once there is room for it.
            if isNear { fill(centers, radius: radius * 0.5, isSquare: isStation, with: border, in: context) }
        }
    }

    /// Points on the screen at the end of the level.
    private static func radius(isStation: Bool, level: Double) -> Double {
        switch level {
        case ...11: isStation ? 3.2 : 2.4
        case 12: isStation ? 4 : 1.9
        case 13: isStation ? 5 : 2.6
        case 14: isStation ? 6 : 4.2
        default: isStation ? 7.5 : 5.5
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
