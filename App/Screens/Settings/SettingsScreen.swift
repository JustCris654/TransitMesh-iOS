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
            Section {
                link("Opzioni dei viaggi", symbol: "slider.horizontal.3", to: .options)
                link("Luoghi salvati", symbol: "star", to: .savedPlaces)
                if !saved.places.recents.isEmpty {
                    DeleteButton(title: "Cancella i recenti") { isForgetting = true }
                        .confirmationDialog(
                            "Cancellare i luoghi usati di recente?", isPresented: $isForgetting, titleVisibility: .visible
                        ) {
                            Button("Cancella i recenti", role: .destructive) { saved.change { $0.forgetRecents() } }
                        }
                }
            }
            Section {
                link("Fonti dei dati", symbol: "info.circle", to: .sources)
                LabeledContent("Versione") { Text(Bundle.main.version).foregroundStyle(.quiet) }
            }
            Section {
                ServerField(services: $services)
                Toggle("Registra i viaggi guidati", isOn: $recordsGuidance)
                link("Viaggi registrati", symbol: "record.circle", to: .tracks)
            } header: {
                Text("Sviluppo")
            } footer: {
                Text("Ogni registrazione dice dove sei stato. Resta su questo dispositivo finché non la condividi.")
            }
        }
        .navigationTitle("Impostazioni")
    }

    private func link(_ title: LocalizedStringKey, symbol: String, to page: Page) -> some View {
        NavigationLink(value: page) {
            Label {
                // Else its element has the square in it, and the audit takes the two grounds for a text without contrast.
                Text(title).accessibilityElement().accessibilityLabel(title)
            } icon: {
                Image(systemName: symbol)
            }
            .labelStyle(.square)
        }
    }
}

/// A row that deletes something.
struct DeleteButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label(title, systemImage: "trash").labelStyle(SquareLabelStyle(ground: .labelGround)).foregroundStyle(.canceled)
        }
        .tint(.canceled)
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
            Text("Indirizzo del server").font(.detail).foregroundStyle(.quiet)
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
