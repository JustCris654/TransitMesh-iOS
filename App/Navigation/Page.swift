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
    case shared(SharedSpot)
    case search(SearchGoal)
    /// The map under a pin, for the same goals as the search.
    case pointPicker(SearchGoal)
    case journeys(Route)
    case journey(OpenJourney)
    /// Of the journey under way: there is one, in `GuidanceService`.
    case guidance
    case savedPlaces
    /// Of every search, from the settings.
    case options
    case settings
    case sources
    /// Of the guidances, for who develops the app.
    case tracks

    /// Pages to read are full, those that belong to a point of the map leave it visible. A trip shows its whole line there.
    @MainActor var openingHeight: PanelHeight {
        switch self {
        case .place, .stop, .point, .shared, .pointPicker, .guidance: .half
        case .trip: .third
        case .journey: .ofJourneys
        case .search, .journeys, .savedPlaces, .options, .settings, .sources, .tracks: .full
        }
    }

    /// Between low and full.
    var middleHeight: PanelHeight { if case .trip = self { .third } else { .half } }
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
    /// As the map had it when it was tapped: the page opens where it is.
    var vehicle: Vehicle?
}

nonisolated extension TripReference {
    /// From the map: the rest comes with the trip.
    init?(_ vehicle: MapVehicle) {
        let seen = vehicle.motion.vehicle
        guard let run = seen.run else { return nil }
        self.init(run: run, line: vehicle.line, headsign: nil, trainNumber: nil, boarding: nil, vehicle: seen)
    }
}

/// A journey of a list. Complete on its own: it can be saved, and guide without asking anything else.
nonisolated struct OpenJourney: Codable, Hashable {
    /// As it was when the traveller opened it, so that the page stays the same one while its times change. How it stands
    /// now is in the model of the page: see `JourneyScreen`.
    let journey: Journey
    /// The search that found it.
    let request: JourneyRequest
    let route: Route
    var visit: Visit?

    /// The path of a page is compared and looked up often, and a journey has thousands of points.
    func hash(into hasher: inout Hasher) {
        hasher.combine(journey.id)
        hasher.combine(route)
    }
}

nonisolated extension Visit {
    func open(_ back: Journey, from route: Route) -> OpenJourney {
        let request = request(at: earliest.instant)
        // "My position" on the way out is a fixed point on the way back.
        func fixed(_ end: Route.End?, at coordinate: Coordinate) -> Route.End? {
            end == .ownPosition ? .chosen(.point(coordinate, near: nil)) : end
        }
        let reversed = Route(
            origin: fixed(route.destination, at: request.origin), destination: fixed(route.origin, at: request.destination),
            time: request.time, isWithoutVehicle: request.options.own == nil ? true : nil)
        return OpenJourney(journey: back, request: request, route: reversed)
    }
}

nonisolated enum PanelHeight: String, Codable {
    case low, third, half, full

    /// Where the traveller pulled the panel over the last journey: the next one opens there. Full at first.
    @MainActor static var ofJourneys: PanelHeight {
        get { AppServices.settings.string(forKey: "journey height").flatMap(PanelHeight.init) ?? .full }
        set { AppServices.settings.set(newValue.rawValue, forKey: "journey height") }
    }
}
