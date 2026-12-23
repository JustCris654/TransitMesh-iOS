import Backend
import Foundation

/// The composition root: what lives as long as the app, made once and handed to the models that need it.
/// No view is needed to make it, so that the system can start the app in the background.
struct AppServices {
    let backend: BackendClient
    let places: PlaceStore

    init(server: URL = ServerAddress.current) {
        backend = BackendClient(server: server)
        places = PlaceStore(client: backend, folder: .cachesDirectory.appending(path: "places"))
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
}
