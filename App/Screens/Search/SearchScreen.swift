import SwiftUI

/// Holds the place of the search.
struct SearchScreen: View {
    let goal: SearchGoal

    var body: some View {
        PanelList { Text("La ricerca arriva presto") }
            .navigationTitle("Cerca")
    }
}
