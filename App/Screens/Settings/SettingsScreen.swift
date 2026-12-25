import Backend
import Domain
import SwiftUI

struct SettingsScreen: View {
    @Binding var services: AppServices

    @Environment(SavedPlacesModel.self) private var saved
    @State private var isForgetting = false
    @AppStorage(GuidanceTrack.settingsKey, store: AppServices.settings) private var recordsGuidance = false

    var body: some View {
        PanelList {
            Section { NavigationLink("Opzioni dei viaggi", value: Page.options) }
            Section {
                NavigationLink("Luoghi salvati", value: Page.savedPlaces)
                if !saved.places.recents.isEmpty {
                    Button("Cancella i recenti", role: .destructive) { isForgetting = true }
                        .confirmationDialog(
                            "Cancellare i luoghi usati di recente?", isPresented: $isForgetting, titleVisibility: .visible
                        ) {
                            Button("Cancella i recenti", role: .destructive) { saved.change { $0.forgetRecents() } }
                        }
                }
            }
            Section {
                NavigationLink("Fonti dei dati", value: Page.sources)
                LabeledContent("Versione") { Text(Bundle.main.version).foregroundStyle(.quiet) }
            }
            Section {
                ServerField(services: $services)
            } header: {
                Text("Sviluppo")
            }
            Section {
                Toggle("Registra i viaggi guidati", isOn: $recordsGuidance)
                NavigationLink("Viaggi registrati", value: Page.tracks)
            } footer: {
                Text("Ogni registrazione dice dove sei stato. Resta su questo dispositivo finché non la condividi.")
                    .foregroundStyle(Color.primary)
            }
        }
        .navigationTitle("Impostazioni")
    }
}

extension Bundle {
    /// "1.0 (12)".
    var version: String {
        "\(infoDictionary?["CFBundleShortVersionString"] ?? "") (\(infoDictionary?["CFBundleVersion"] ?? ""))"
    }
}

private struct ServerField: View {
    @Binding var services: AppServices
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Indirizzo del server").font(.subheadline).foregroundStyle(.quiet)
            TextField("Indirizzo del server", text: $text, axis: .vertical)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .frame(minHeight: 32)
        }
        .onAppear { text = services.backend.server.absoluteString }
        if text != services.backend.server.absoluteString {
            Button("Usa questo server") { use(address) }
                .disabled(address == nil)
        }
        if ServerAddress.isChosen {
            Button("Torna a quello predefinito") { use(nil) }
        }
    }

    private var address: URL? {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.host() != nil,
            url.scheme == "https" || url.scheme == "http"
        else { return nil }
        return url
    }

    private func use(_ address: URL?) {
        ServerAddress.choose(address)
        services = AppServices()
        text = services.backend.server.absoluteString
    }
}
