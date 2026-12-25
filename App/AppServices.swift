import Backend
import Foundation

/// The composition root: what lives as long as the app, made once and handed to the models that need it.
/// No view is needed to make it, so that the system can start the app in the background.
struct AppServices {
    let backend: BackendClient
    let addresses: AddressClient
    let places: PlaceStore
    let feedNames: FeedNames
    let preferences = Preferences()
    /// These are the same after a change of the server: one knows whether the app is in front and who listens to it, the
    /// others belong to the traveller.
    let location = Self.location
    let saved = Self.saved
    let guidance = Self.guidance

    private static let location = LocationService()
    private static let saved = SavedPlacesModel(folder: folder(.applicationSupportDirectory))
    private static let guidance = GuidanceService(folder: folder(.applicationSupportDirectory))
    static let placesFolder = folder(.cachesDirectory.appending(path: "places"))
    static let tracksFolder = folder(.applicationSupportDirectory.appending(path: "tracks"))
    /// All that the app keeps in UserDefaults.
    #if DEBUG
        static let settings = TestHooks.settings ?? .standard
    #else
        static let settings = UserDefaults.standard
    #endif

    init(server: URL = ServerAddress.current) {
        let addressServer = ServerAddress.built("AddressServerURL")
        #if DEBUG
            backend = BackendClient(server: server, session: TestHooks.session ?? .shared)
            addresses =
                TestHooks.session.map { AddressClient(server: addressServer, session: $0) }
                ?? AddressClient(server: addressServer)
        #else
            backend = BackendClient(server: server)
            addresses = AddressClient(server: addressServer)
        #endif
        places = PlaceStore(client: backend, folder: Self.placesFolder)
        feedNames = FeedNames(backend: backend)
    }

    private static func folder(_ folder: URL) -> URL {
        #if DEBUG
            TestHooks.folder(for: folder)
        #else
            folder
        #endif
    }
}

enum ServerAddress {
    static let settingsKey = "serverAddress"

    /// The one of the developer settings, else the one of the build.
    static var current: URL {
        AppServices.settings.string(forKey: settingsKey).flatMap { URL(string: $0) } ?? built("ServerURL")
    }

    /// From Config/Local.xcconfig, through a key of Info.plist.
    static func built(_ key: String) -> URL {
        let address = (Bundle.main.infoDictionary?[key] as? String).flatMap { URL(string: $0) }
        guard let address else { fatalError("Info.plist has no valid \(key)") }
        return address
    }

    static var isChosen: Bool { AppServices.settings.string(forKey: settingsKey) != nil }

    /// `nil`: back to the one of the build. The saved places belong to the old server.
    static func choose(_ address: URL?) {
        AppServices.settings.set(address?.absoluteString, forKey: settingsKey)
        try? FileManager.default.removeItem(at: AppServices.placesFolder)
    }
}
