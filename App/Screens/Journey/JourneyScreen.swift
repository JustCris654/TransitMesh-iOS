import Domain
import SwiftUI

/// Holds the place of a journey.
struct JourneyScreen: View {
    let open: OpenJourney
    /// Has the present form of the journey, and takes the new one: `journey(_:)` and `replace(_:with:)`.
    let list: JourneysModel

    var body: some View {
        let journey = list.journey(open.journey.id) ?? open.journey
        PanelList {
            JourneyRow(journey: JourneySummary(journey, label: nil, hasLeft: false, now: .now))
            Text("Il viaggio arriva presto")
        }
        .navigationTitle("Viaggio")
    }
}
