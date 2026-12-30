import Domain
import SwiftUI

/// The map under a pin, which the page of the map draws, and here the name of what is under it.
struct PointPickerScreen: View {
    let goal: SearchGoal
    let name: PointName

    @Environment(Router.self) private var router
    @Environment(MapModel.self) private var map
    @Environment(LocationService.self) private var location
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        PanelList {
            Section {
                if point == nil {
                    Label("Avvicina la mappa per scegliere un punto", systemImage: "plus.magnifyingglass")
                        .labelStyle(.square).frame(minHeight: 44)
                } else if let end {
                    EndRow(end: end, distance: location.distance(to: end.coordinate))
                } else {
                    EndRow(end: .placeholder, distance: nil).redacted(reason: .placeholder)
                }
            } footer: {
                Text("Sposta la mappa sotto lo spillo")
            }
        }
        .navigationTitle("Scegli sulla mappa")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Usa questo punto", systemImage: "checkmark") {
                    if let end { router.choose(end, for: goal, saved: saved) }
                }
                .disabled(end == nil)
            }
        }
        .onAppear {
            // Here only the finger moves the map, not the steps of the traveller.
            map.isFollowing = false
            if point == nil, let position = location.position { map.show(position.coordinate) }
        }
        .task { await location.keepUpdating() }
        .task(id: point) {
            if let point { await name.find(at: point) }
        }
    }

    /// What is under the pin. `nil` while the map moves, and until its name is here: the last one is of another point.
    private var end: JourneyEnd? {
        !map.isMoving && name.end?.coordinate == point ? name.end : nil
    }

    /// `nil` from so far away that a finger is a kilometre.
    private var point: Coordinate? {
        guard let area = map.visibleArea, area.north - area.south < 0.05 else { return nil }
        return area.center
    }
}
