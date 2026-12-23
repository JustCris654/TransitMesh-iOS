import SwiftUI

/// Holds the place of the journeys.
struct JourneysScreen: View {
    let route: Route

    var body: some View {
        PanelList { Text("I viaggi arrivano presto") }
            .navigationTitle("Viaggi")
    }
}
