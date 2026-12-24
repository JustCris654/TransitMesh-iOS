import Domain
import SwiftUI

/// Holds the place of a journey.
///
/// How the journey stands now belongs to a model of this page, made from `open` and kept in the `Router`. Not to the list:
/// after a relaunch it has no journeys yet, and it knows another departure by another id.
struct JourneyScreen: View {
    let open: OpenJourney
    /// Takes a copy of each new form, for who goes back: `replace(_:with:)`.
    let list: JourneysModel

    var body: some View {
        PanelList {
            JourneyRow(journey: JourneySummary(open.journey, label: nil, hasLeft: false, now: .now))
            Text("Il viaggio arriva presto")
        }
        .navigationTitle("Viaggio")
    }
}
