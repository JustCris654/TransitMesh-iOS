import Domain

/// From where to where and when, as the traveller chose it.
nonisolated struct Route: Codable, Hashable {
    enum End: Codable, Hashable {
        /// Wherever the traveller is at the moment of the search.
        case ownPosition
        case chosen(JourneyEnd)

        /// See `JourneyEnd.place`.
        var place: StopID? { if case .chosen(let end) = self { end.place } else { nil } }
    }

    /// `nil`: not chosen yet.
    var origin: End? = .ownPosition
    var destination: End?
    /// It belongs to this search and not to the options, which are remembered: another end keeps it, a new search does not.
    var time = JourneyRequest.Time.now
    /// Minutes at the destination, excluding both walks. A new search starts as one way.
    var minimumStay: Int?
    /// For who searches on the way and has left their own vehicle behind: the journeys go on without it. `false`: they go by
    /// way of it, wherever they end. `nil`: it is where the traveller says, in `SavedPlaces.parked`, else with them.
    var isWithoutVehicle: Bool?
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

    /// The journeys that a choice opens. `nil`: none, it is only saved.
    func route(with end: Route.End) -> Route? {
        switch self {
        case .destination:
            return Route(destination: end)
        case .newOrigin(var route):
            route.origin = end
            return route
        case .newDestination(var route):
            route.destination = end
            return route
        case .home, .work:
            return nil
        }
    }
}
