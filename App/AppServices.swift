import Backend
import Foundation

/// The composition root: what lives as long as the app, made once and handed to the models that need it.
/// No view is needed to make it, so that the system can start the app in the background.
struct AppServices {
    let backend: BackendClient
    let places: PlaceStore
    let location = LocationService()

    static let placesFolder = URL.cachesDirectory.appending(path: "places")

    init(server: URL = ServerAddress.current) {
        #if DEBUG
            backend = BackendClient(server: server, session: TestHooks.session)
        #else
            backend = BackendClient(server: server)
        #endif
        places = PlaceStore(client: backend, folder: Self.placesFolder)
    }
}

enum ServerAddress {
    static let settingsKey = "serverAddress"

    /// The one of the developer settings, else the one of the build (`SERVER_URL` in Config/Local.xcconfig).
    static var current: URL {
        let chosen = UserDefaults.standard.string(forKey: settingsKey).flatMap { URL(string: $0) }
        let built = (Bundle.main.infoDictionary?["ServerURL"] as? String).flatMap { URL(string: $0) }
        guard let address = chosen ?? built else { fatalError("Info.plist has no valid ServerURL") }
        return address
    }

    static var isChosen: Bool { UserDefaults.standard.string(forKey: settingsKey) != nil }

    /// `nil`: back to the one of the build. The saved places belong to the old server.
    static func choose(_ address: URL?) {
        UserDefaults.standard.set(address?.absoluteString, forKey: settingsKey)
        try? FileManager.default.removeItem(at: AppServices.placesFolder)
    }
}
