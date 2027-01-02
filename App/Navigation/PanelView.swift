import Domain
import SwiftUI

/// Everything that is not the map. The same view in the sheet and in the column.
struct PanelView: View {
    @Binding var services: AppServices
    let home: HomeModel
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        @Bindable var saved = services.saved
        NavigationStack(path: $router.path) {
            HomeScreen(model: home)
                .showsOnMap(page: nil)
                .navigationDestination(for: Page.self) { page in
                    destination(page)
                        // A page can take the place of another one in the path, as after a second tap on the map: without
                        // it the stack keeps the state and the tasks of the first.
                        .id(page)
                        // On every page: without it a page takes the style of the one before.
                        .navigationBarTitleDisplayMode(.inline)
                }
        }
        .environment(\.directSourceURLs, sourceURLs)
        .alert("Non salvato", isPresented: $saved.isChangeLost) {
        } message: {
            Text(saved.failure?.text ?? "")
        }
    }

    private var sourceURLs: [URL] {
        switch router.path.last {
        case .settings, .sources, .tracks, .options, .shared, .savedPlaces: []
        default: services.feedNames.directSources(in: nil)
        }
    }

    @ViewBuilder private func destination(_ page: Page) -> some View {
        switch page {
        case .place(let place):
            let model = router.model(for: page) { PlaceModel(place: place, services: services) }
            PlaceScreen(model: model).showsOnMap(MapContent(of: model), page: page)
        case .stop(let stop):
            let model = router.model(for: page) { PlaceModel(stop: stop, services: services) }
            PlaceScreen(model: model).showsOnMap(MapContent(of: model), page: page)
        case .trip(let trip):
            let model = router.model(for: page) { TripModel(trip: trip, backend: services.backend) }
            TripScreen(model: model)
                .showsOnMap(MapContent(paths: model.paths, vehicles: model.vehicles), page: page)
        case .point(let end):
            let name = router.model(for: page) { PointName(addresses: services.addresses) }
            PointScreen(end: end, name: name)
                .showsOnMap(MapContent(point: end.coordinate), page: page)
        case .shared(let spot):
            let model = router.model(for: page) { SharedModel(spot: spot, services: services) }
            SharedScreen(model: model).showsOnMap(MapContent(point: spot.coordinate), page: page)
        case .search(let goal):
            let model = router.model(for: page) { SearchModel(goal: goal, services: services) }
            SearchScreen(goal: goal, model: model).showsOnMap(page: page)
        case .pointPicker(let goal):
            let name = router.model(for: page) { PointName(addresses: services.addresses) }
            PointPickerScreen(goal: goal, name: name)
                .showsOnMap(MapContent(isPicking: true), page: page)
        case .journeys(let route):
            let model = journeys(of: route)
            JourneysScreen(model: model)
                .showsOnMap(MapContent(paths: model.paths), page: page)
        case .journey(let open):
            let model = router.model(for: page) {
                let active = services.guidance.session?.returning
                return JourneyModel(
                    open: open, list: journeys(of: open.route), backend: services.backend,
                    returning: open.visit?.id == active?.visit.id ? active : nil)
            }
            JourneyScreen(model: model)
                .showsOnMap(MapContent(paths: model.onMap.paths, vehicles: model.onMap.vehicles), page: page)
        case .guidance:
            let session = services.guidance.session
            GuidanceScreen()
                .showsOnMap(
                    MapContent(
                        paths: session?.paths ?? [], vehicles: [session?.map.vehicle].compactMap(\.self),
                        focus: session?.map.focus),
                    page: page)
        case .savedPlaces:
            SavedPlacesScreen().showsOnMap(page: page)
        case .options:
            PanelList {
                OptionsForm(
                    preferences: services.preferences, feedNames: services.feedNames,
                    parked: services.saved.places.parked(at: .now))
            }
            .navigationTitle("Opzioni dei viaggi")
            // The rows of the own vehicle come with the server, also when it is back only now.
            .whileVisible {
                await services.feedNames.load()
                return services.feedNames.ownVehicles == nil ? .seconds(5) : nil
            }
            .showsOnMap(page: page)
        case .settings:
            SettingsScreen(services: $services).showsOnMap(page: page)
        case .sources:
            SourcesScreen(backend: services.backend).showsOnMap(page: page)
        case .tracks:
            TracksScreen().showsOnMap(page: page)
        }
    }

    /// One model for the list and for the journey that is open: what one learns, the other shows.
    private func journeys(of route: Route) -> JourneysModel {
        router.model(for: .journeys(route)) { JourneysModel(route: route, services: services) }
    }
}

extension MapContent {
    /// A stop that is gone is only the point where it was.
    fileprivate init(of model: PlaceModel) {
        self = model.isGone ? MapContent(point: model.place.coordinate) : MapContent(place: model.place)
    }
}
