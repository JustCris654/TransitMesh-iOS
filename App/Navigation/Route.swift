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

    /// Where the own vehicle is for who searches on the way, when it is not with them.
    enum VehiclePlace: Codable, Hashable {
        case parked(ParkedVehicle)
        /// The journey did without it.
        case leftBehind
    }

    /// `nil`: not chosen yet.
    var origin: End? = .ownPosition
    var destination: End?
    /// It belongs to this search and not to the options, which are remembered: another end keeps it, a new search does not.
    var time = JourneyRequest.Time.now
    /// `nil`: where the traveller says that it is, in `SavedPlaces.parked`, else with them.
    var vehicle: VehiclePlace?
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
