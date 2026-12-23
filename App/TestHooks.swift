#if DEBUG
    import Domain
    import Foundation

    /// What the UI tests ask with launch arguments.
    enum TestHooks {
        /// `-openStop feed/stop`: opens the page of a stop without a tap on the map.
        static var openedStop: Page? {
            guard let parts = UserDefaults.standard.string(forKey: "openStop")?.split(separator: "/", maxSplits: 1),
                parts.count == 2
            else { return nil }
            let id = StopID(feed: String(parts[0]), stop: String(parts[1]))
            return .stop(Stop(id: id, name: id.stop, coordinate: Coordinate(latitude: 45.4823, longitude: 12.2317)))
        }
    }
#endif
