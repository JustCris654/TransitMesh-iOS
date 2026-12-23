import SwiftUI

/// Brings the map to the traveller and lets it follow. The first tap asks for the permission.
struct MyPositionButton: View {
    let model: MapModel
    let location: LocationService

    @State private var isExplaining = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(action: tapped) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(minWidth: 32, minHeight: 32)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("La mia posizione")
        .accessibilityValue(value)
        .alert("Posizione non consentita", isPresented: $isExplaining) {
            Button("Impostazioni") {
                if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Per vedere dove sei, consenti la posizione a TransitMesh nelle Impostazioni.")
        }
    }

    private var isDenied: Bool { location.permission == .denied }
    private var isFollowing: Bool { model.isFollowing && location.permission.isGranted }

    private var symbol: String {
        isDenied ? "location.slash" : isFollowing ? "location.fill" : "location"
    }

    private var value: Text {
        isDenied ? Text("Non consentita") : isFollowing ? Text("La mappa ti segue") : Text(verbatim: "")
    }

    private func tapped() {
        if isDenied {
            isExplaining = true
            return
        }
        if location.permission == .notAsked { location.request() }
        model.isFollowing = true
    }
}
