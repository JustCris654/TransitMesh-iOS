import SwiftUI

@main
struct TransitMeshApp: App {
    @State private var services = AppServices()
    @State private var router = Router()

    init() {
        // Else the system keeps Command-F for "Trova", which looks into a text: no page has one.
        let menu = UIMainMenuSystem.Configuration()
        menu.findingPreference = .removed
        UIMainMenuSystem.shared.setBuildConfiguration(menu)
    }

    var body: some Scene {
        WindowGroup {
            RootView(services: $services, router: router)
        }
        .commands {
            CommandGroup(after: .pasteboard) {
                Button("Cerca", systemImage: "magnifyingglass", action: router.openSearch).keyboardShortcut("f")
            }
        }
    }
}
