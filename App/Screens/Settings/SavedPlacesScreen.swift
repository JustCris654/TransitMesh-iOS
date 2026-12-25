import Domain
import SwiftUI

/// Casa, Lavoro and the favourites, to change them.
struct SavedPlacesScreen: View {
    @Environment(SavedPlacesModel.self) private var saved

    var body: some View {
        PanelList {
            if let failure = saved.failure { SavedFailureRow(failure: failure) }
            Section {
                ForEach(OwnPlace.allCases, id: \.self, content: row)
                    .onDelete { indexes in
                        saved.change { places in indexes.forEach { places[OwnPlace.allCases[$0]] = nil } }
                    }
            }
            Section {
                ForEach(saved.places.favorites) { stop in
                    NavigationLink(value: saved.page(of: stop)) { EndRow(end: .stop(stop), distance: nil) }
                        .getsFocusBack { $0 == saved.page(of: stop) }
                        .listRowInsets(.vertical, 0)
                }
                .onMove { from, to in saved.change { $0.favorites.move(fromOffsets: from, toOffset: to) } }
                .onDelete { indexes in saved.change { $0.favorites.remove(atOffsets: indexes) } }
                if saved.places.favorites.isEmpty { Text("Tocca la stella nella pagina di una fermata") }
            } header: {
                Text("Preferiti")
            }
        }
        .navigationTitle("Luoghi salvati")
        .toolbar { EditButton() }
    }

    /// A tap sets it, or changes it.
    private func row(_ place: OwnPlace) -> some View {
        NavigationLink(value: Page.search(place.goal)) {
            if let end = saved.places[place] {
                EndRow(end: end, ownPlace: place, distance: nil)
            } else {
                Label("Imposta \(place.title)", systemImage: place.symbol)
            }
        }
        .getsFocusBack { $0 == .search(place.goal) }
        .listRowInsets(.vertical, 0)
        .deleteDisabled(saved.places[place] == nil)
    }
}

/// Why the saved places are not here, or do not change.
struct SavedFailureRow: View {
    let failure: SavedPlacesModel.Failure

    var body: some View {
        Label {
            Text(failure.text)
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(.late)
        }
    }
}
