import Domain
import MapKit
import SwiftUI

struct MapView: View {
    let model: MapModel
    let services: AppServices

    var body: some View {
        MapCanvas(
            model: model, services: services, selectedPlace: model.selectedPlace, pin: model.pin, isPicking: model.isPicking,
            paths: model.paths, vehicles: model.vehicles, layers: model.layers, margins: model.margins,
            isCovered: model.isCovered, request: model.request, isFollowing: model.isFollowing,
            sight: model.focus?.sight,
            hasPosition: services.location.permission.isGranted
        )
        .ignoresSafeArea()
        .overlay(alignment: .bottomTrailing) {
            if !model.isCovered {
                DirectSources(urls: services.feedNames.directSources(in: model.visibleArea))
                    .padding(.trailing, 12)
                    .padding(.bottom, model.margins.bottom + 32)
            }
        }
        .whileVisible {
            await services.feedNames.load()
            return services.feedNames.area == nil ? .seconds(30) : nil
        }
    }
}

/// The values are read by `MapView`, so that SwiftUI knows when to update the map.
private struct MapCanvas: UIViewRepresentable {
    let model: MapModel
    let services: AppServices
    let selectedPlace: Place?
    let pin: Coordinate?
    let isPicking: Bool
    let paths: [MapPath]
    let vehicles: [MapVehicle]
    let layers: MapLayers
    let margins: EdgeInsets
    let isCovered: Bool
    let request: (number: Int, target: MapModel.Target)?
    let isFollowing: Bool
    let sight: MapFocus.Sight?
    let hasPosition: Bool

    func makeCoordinator() -> MapCoordinator {
        MapCoordinator(model: model, services: services)
    }

    func makeUIView(context: Context) -> MKMapView {
        context.coordinator.map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.setMargins(margins)
        coordinator.select(selectedPlace)
        coordinator.show(pin: pin)
        coordinator.setPicking(isPicking)
        coordinator.show(paths)
        coordinator.show(vehicles)
        coordinator.show(layers, isCovered: isCovered)
        if let request { coordinator.move(request) }
        coordinator.setPosition(isShown: hasPosition, isFollowed: isFollowing, sight: sight)
    }

    static func dismantleUIView(_ map: MKMapView, coordinator: MapCoordinator) {
        coordinator.stop()
    }
}
