import SwiftUI

@main
struct TransitMeshApp: App {
    private let services = AppServices()

    var body: some Scene {
        WindowGroup {
            RootView(services: services)
        }
    }
}
