import Backend
import SwiftUI

struct SettingsScreen: View {
    @Binding var services: AppServices

    var body: some View {
        Form {
            Section {
                NavigationLink("Fonti dei dati", value: Page.sources)
                LabeledContent("Versione") { Text(version).foregroundStyle(.quiet) }
            }
            Section {
                ServerField(services: $services)
            } header: {
                Text("Sviluppo").foregroundStyle(.quiet)
            } footer: {
                Text("Il server che dà fermate, orari e viaggi.").foregroundStyle(.quiet)
            }
        }
        .navigationTitle("Impostazioni")
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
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
