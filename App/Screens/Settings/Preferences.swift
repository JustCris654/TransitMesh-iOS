import Domain
import Foundation
import Observation

/// What the traveller chose once for every search, kept in UserDefaults. The options of the journeys and the settings
/// change the same one.
@Observable
final class Preferences {
    var options: JourneyOptions {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(options), forKey: Self.key) }
    }

    private static let key = "journeyOptions"

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        options = saved.flatMap { try? JSONDecoder().decode(JourneyOptions.self, from: $0) } ?? JourneyOptions()
    }
}
