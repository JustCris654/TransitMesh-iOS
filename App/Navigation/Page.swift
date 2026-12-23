import Domain

/// A page of the panel: ids, and what is needed to show its title at once. It can be saved and restored.
nonisolated enum Page: Codable, Hashable {
    case place(Place)
    /// A stop whose place is not known yet, such as one of a trip.
    case stop(Stop)
    case trip(TripReference)
    case search(SearchGoal)
    case journeys(Route)
    case settings
    case sources

    /// Pages to read are full, those that belong to a point of the map leave it visible.
    var openingHeight: PanelHeight {
        switch self {
        case .place, .stop: .half
        case .trip, .search, .journeys, .settings, .sources: .full
        }
    }
}

nonisolated struct TripReference: Codable, Hashable {
    var run: RunID
    var line: Line
    var headsign: String?
    var trainNumber: String?
    /// Where the traveller gets on.
    var stop: StopID?
}

nonisolated enum PanelHeight: String, Codable {
    case low, half, full
}
