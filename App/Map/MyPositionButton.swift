import SwiftUI

/// Brings the map to the traveller and lets it follow. The first tap asks for the permission.
struct MyPositionButton: View {
    let model: MapModel
    let location: LocationService
    /// To be shown with `explainsPosition` by the panel.
    @Binding var isExplaining: Bool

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

extension View {
    /// What to do when the position is denied.
    func explainsPosition(isPresented: Binding<Bool>) -> some View {
        modifier(PositionExplanation(isPresented: isPresented))
    }
}

private struct PositionExplanation: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.alert("Posizione non consentita", isPresented: $isPresented) {
            Button("Impostazioni") {
                openURL(.settingsOfTheApp)
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Per vedere dove sei, consenti la posizione a TransitMesh nelle Impostazioni.")
        }
    }
}

extension URL {
    /// Where the traveller can allow the position.
    static var settingsOfTheApp: URL {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { fatalError("a constant of the system") }
        return url
    }
}
