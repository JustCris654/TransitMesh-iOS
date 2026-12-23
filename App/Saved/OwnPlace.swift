import Domain
import Foundation

/// Casa and Lavoro: like the other saved places, but each one has a name and a place of its own.
enum OwnPlace: CaseIterable {
    case home, work

    var title: String {
        switch self {
        case .home: String(localized: "Casa")
        case .work: String(localized: "Lavoro")
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .work: "briefcase"
        }
    }

    /// To choose it.
    var goal: SearchGoal {
        switch self {
        case .home: .home
        case .work: .work
        }
    }
}

extension SavedPlaces {
    subscript(place: OwnPlace) -> JourneyEnd? {
        get {
            switch place {
            case .home: home
            case .work: work
            }
        }
        set {
            switch place {
            case .home: home = newValue
            case .work: work = newValue
            }
        }
    }
}
