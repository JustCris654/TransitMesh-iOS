import Domain
import SwiftUI

/// An address, or a point where the finger was held on the map.
struct PointScreen: View {
    let end: JourneyEnd
    let name: PointName

    @Environment(LocationService.self) private var location

    var body: some View {
        let end = name.end ?? end
        PanelList {
            if end.title.isLongTitle { Text(end.title).font(.headline) }
            GoHereButton(end: end)
            LeaveFromHereButton(end: end)
        }
        .navigationTitle(end.title)
        .navigationSubtitle(
            [end.town(isFar: true), location.distance(to: end.coordinate).map(Texts.distance)].compactMap(\.self)
                .joined(separator: " · ")
        )
        .task {
            if case .point(let point, near: nil) = self.end { await name.find(at: point) }
        }
        .task { await location.keepUpdating() }
    }
}

// The two ways into a journey from the page of a stop or of a point.

struct GoHereButton: View {
    let end: JourneyEnd

    @Environment(Router.self) private var router
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        Button("Vai qui", systemImage: "arrow.triangle.turn.up.right.diamond") {
            router.choose(end, for: .destination, saved: saved)
        }
    }
}

/// Where to go is still to be chosen: the journeys open after it.
struct LeaveFromHereButton: View {
    let end: JourneyEnd

    @Environment(Router.self) private var router
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        Button("Parti da qui", systemImage: "figure.walk.departure") {
            saved.remember(end)
            router.path.append(.search(.newDestination(of: Route(origin: .chosen(end)))))
        }
    }
}
