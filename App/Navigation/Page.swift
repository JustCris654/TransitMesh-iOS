import Domain
import Foundation

/// A page of the panel: ids, and what is needed to show its title at once. It can be saved and restored.
nonisolated enum Page: Codable, Hashable {
    case place(Place)
    /// A stop whose place is not known yet, such as one of a trip.
    case stop(Stop)
    case trip(TripReference)
    /// An address, or a point where the finger was held on the map.
    case point(JourneyEnd)
    case search(SearchGoal)
    /// The map under a pin, for the same goals as the search.
    case pointPicker(SearchGoal)
    case journeys(Route)
    case savedPlaces
    /// Of every search, from the settings.
    case options
    case settings
    case sources

    /// Pages to read are full, those that belong to a point of the map leave it visible.
    var openingHeight: PanelHeight {
        switch self {
        case .place, .stop, .point, .pointPicker: .half
        case .trip, .search, .journeys, .savedPlaces, .options, .settings, .sources: .full
        }
    }
}

nonisolated struct TripReference: Codable, Hashable {
    /// Where the traveller gets on. A run can pass twice at a stop: the time tells which passage it is.
    struct Boarding: Codable, Hashable {
        let stop: StopID
        let time: Date
    }

    let run: RunID
    let line: Line
    let headsign: String?
    let trainNumber: String?
    let boarding: Boarding?
}

nonisolated enum PanelHeight: String, Codable {
    case low, half, full
}
