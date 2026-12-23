import Domain

/// From where to where, as the traveller chose it.
nonisolated struct Route: Codable, Hashable {
    enum End: Codable, Hashable {
        /// Wherever the traveller is at the moment of the search.
        case ownPosition
        case chosen(JourneyEnd)
    }

    /// `nil`: not chosen yet.
    var origin: End? = .ownPosition
    var destination: End?
}

/// What a choice on the search page is for.
nonisolated enum SearchGoal: Codable, Hashable {
    /// From the home: the choice opens the journeys from the own position.
    case destination
    /// One end of the journeys on the page before: the choice changes it there.
    case newOrigin(of: Route)
    case newDestination(of: Route)
    /// The choice is saved as Casa, or Lavoro.
    case home, work
}
