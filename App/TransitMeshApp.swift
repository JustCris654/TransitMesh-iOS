import SwiftUI

@main
struct TransitMeshApp: App {
    @State private var services = AppServices()

    var body: some Scene {
        WindowGroup {
            RootView(services: $services)
        }
    }
}
