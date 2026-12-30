import SwiftUI

/// Other journeys to go on with. A tap asks first: the journey is not to change by a touch in a pocket, and the question
/// names what was touched, also when the rows have moved under the finger.
struct WaySection: View {
    let ways: GuidanceWays
    let choose: (GuidanceWays.Way) -> Void

    var body: some View {
        Section {
            ForEach(ways.ways) { way in
                WayRow(way: way, isOld: ways.isOld) { choose(way) }.rowGround(.neutral, isAlone: true)
            }
        } header: {
            Text(ways.title)
        } footer: {
            if let knownAt = ways.knownAt { AgeText(receivedAt: knownAt) }
        }
    }
}

private struct WayRow: View {
    let way: GuidanceWays.Way
    let isOld: Bool
    let choose: () -> Void

    @State private var isAsking = false

    var body: some View {
        Button {
            isAsking = true
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                if let text = way.staysAboard { Text(text).font(.row, weight: .semibold) }
                JourneyRow(journey: way.summary, isOld: isOld)
            }
            .foregroundStyle(Color.primary)
        }
        .accessibilityLabel(way.spoken)
        .accessibilityHint("Segui questo viaggio")
        .confirmationDialog("Vuoi cambiare viaggio?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Segui questo viaggio", action: choose)
        } message: {
            Text(way.question)
        }
    }
}
