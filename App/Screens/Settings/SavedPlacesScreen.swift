import Domain
import SwiftUI

/// Casa, Lavoro and the favourites, to change them.
struct SavedPlacesScreen: View {
    @Environment(SavedPlacesModel.self) private var saved

    /// The list does not read the background of a row again when the traveller moves it: with another id each row is a new
    /// one, else the corners of the block stay on the rows that were its ends.
    @State private var moves = 0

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
                        .id(moves)
                }
                .onMove { from, to in
                    saved.change { $0.favorites.move(fromOffsets: from, toOffset: to) }
                    moves += 1
                }
                .onDelete { indexes in saved.change { $0.favorites.remove(atOffsets: indexes) } }
                if saved.places.favorites.isEmpty { Text("Tocca la stella nella pagina di una fermata") }
            } header: {
                Text("Preferiti")
            }
        }
        .navigationTitle("Luoghi salvati")
        .toolbar { EditButton().font(.row, weight: .semibold) }
    }

    /// A tap sets it, or changes it.
    private func row(_ place: OwnPlace) -> some View {
        NavigationLink(value: Page.search(place.goal)) {
            if let end = saved.places[place] {
                EndRow(end: end, ownPlace: place, distance: nil)
            } else {
                Label("Imposta \(place.title)", systemImage: place.symbol).labelStyle(.square).padding(.vertical, 9)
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
        AttentionLabel(symbol: "exclamationmark.circle") { Text(failure.text) }.rowGround(.attention)
    }
}
