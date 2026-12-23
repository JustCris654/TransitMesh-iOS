import Backend
import Foundation

/// The composition root: what lives as long as the app, made once and handed to the models that need it.
/// No view is needed to make it, so that the system can start the app in the background.
struct AppServices {
    let backend: BackendClient
    let addresses: AddressClient
    let places: PlaceStore
    let feedNames: FeedNames
    /// The same one after a change of the server: it knows whether the app is in front, and who listens to it.
    let location = Self.location

    private static let location = LocationService()
    static let placesFolder = URL.cachesDirectory.appending(path: "places")

    init(server: URL = ServerAddress.current) {
        #if DEBUG
            backend = BackendClient(server: server, session: TestHooks.session)
        #else
            backend = BackendClient(server: server)
        #endif
        addresses = AddressClient(server: ServerAddress.built("AddressServerURL"))
        places = PlaceStore(client: backend, folder: Self.placesFolder)
        feedNames = FeedNames(backend: backend)
    }
}

enum ServerAddress {
    static let settingsKey = "serverAddress"

    /// The one of the developer settings, else the one of the build.
    static var current: URL {
        UserDefaults.standard.string(forKey: settingsKey).flatMap { URL(string: $0) } ?? built("ServerURL")
    }

    /// From Config/Local.xcconfig, through a key of Info.plist.
    static func built(_ key: String) -> URL {
        let address = (Bundle.main.infoDictionary?[key] as? String).flatMap { URL(string: $0) }
        guard let address else { fatalError("Info.plist has no valid \(key)") }
        return address
    }

    static var isChosen: Bool { UserDefaults.standard.string(forKey: settingsKey) != nil }

    /// `nil`: back to the one of the build. The saved places belong to the old server.
    static func choose(_ address: URL?) {
        UserDefaults.standard.set(address?.absoluteString, forKey: settingsKey)
        try? FileManager.default.removeItem(at: AppServices.placesFolder)
    }
}
