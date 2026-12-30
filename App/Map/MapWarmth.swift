import MapKit

/// Brings the bright blue and white of Apple's light map close to the colours of the panel. In dark mode it would make the
/// names on the water harder to read.
///
/// A polygon, which MapKit draws together with the map. The tiles of a renderer of our own come later than the map: while it
/// moves, a strip at its edge would still be bright blue.
nonisolated final class MapWarmth: MKPolygon {
    static func overWorld() -> MapWarmth {
        let world = MKMapRect.world
        let corners = [
            world.origin, MKMapPoint(x: world.maxX, y: world.minY), MKMapPoint(x: world.maxX, y: world.maxY),
            MKMapPoint(x: world.minX, y: world.maxY),
        ]
        return MapWarmth(points: corners, count: corners.count)
    }

    @MainActor var renderer: MKOverlayRenderer {
        let renderer = MKPolygonRenderer(polygon: self)
        renderer.fillColor = UIColor(red: 0xF1 / 255, green: 0xE4 / 255, blue: 0xCF / 255, alpha: 1)
        // Only hue and saturation: what is light stays light, so the streets and the names stand out as before.
        renderer.blendMode = .color
        renderer.alpha = 0.5
        return renderer
    }
}
