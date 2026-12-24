import Backend
import Domain
import Foundation
import Observation

/// Favourites, Casa, Lavoro and recents, for the whole app.
@Observable
final class SavedPlacesModel {
    enum Failure: Hashable {
        /// Written by a later version of the app.
        case newerVersion
        case notRead
        case notWritten
    }

    /// As on the disk: a change that could not be written is not here either.
    private(set) var places = SavedPlaces()
    /// Until a later question to the file succeeds.
    private(set) var failure: Failure?
    /// The traveller changed something and it was not saved: to be said at once.
    var isChangeLost = false

    /// The places of the saved stops now, by their id.
    private(set) var found: [StopID: Place] = [:]
    /// The saved stops that the timetables do not have now.
    private(set) var gone: Set<StopID> = []
    /// Those of a feed that the server ran without: they come back with it.
    @ObservationIgnored private var missing: Set<StopID> = []
    /// The last question about all the saved stops.
    @ObservationIgnored private var asked: (server: URL, at: Date)?
    @ObservationIgnored private var isRead = false

    /// It takes about a millisecond, so the main actor owns it.
    private let file: SavedPlacesFile

    init(folder: URL) {
        file = SavedPlacesFile(folder: folder)
    }

    func load() {
        do {
            places = try file.read()
            isRead = true
            failure = nil
        } catch {
            failure = error is SavedPlacesFile.NewerVersion ? .newerVersion : .notRead
        }
    }

    /// What the traveller asked for.
    func change(_ change: (inout SavedPlaces) -> Void) {
        if !write(change) { isChangeLost = true }
    }

    func remember(_ end: JourneyEnd) {
        write { $0.remember(end) }
    }

    @discardableResult private func write(_ change: (inout SavedPlaces) -> Void) -> Bool {
        do {
            places = try file.update(change)
            failure = nil
        } catch {
            failure = error is SavedPlacesFile.NewerVersion ? .newerVersion : .notWritten
        }
        return failure == nil
    }

    func setFavorite(_ place: Place, _ isFavorite: Bool) {
        change { $0.setFavorite(place, isFavorite) }
        found[place.id] = place
    }

    /// The page of a saved stop.
    func page(of stop: SavedStop) -> Page {
        found[stop.id].map(Page.place) ?? .stop(Stop(stop))
    }

    /// To be called with each refresh. Asks where the saved stops are now, and renews those that are gone with a new
    /// timetable: all of them once in an hour, because the app can live for days, and each time those that are missing.
    func findStops(with backend: BackendClient) async throws {
        guard isRead else { return }
        let ends = [places.home, places.work].compactMap(\.self) + places.recents
        var stops = places.favorites
        for case .stop(let stop) in ends where !stops.contains(where: { $0.id == stop.id }) { stops.append(stop) }
        let isAsked = asked.map { $0.server == backend.server && $0.at.timeIntervalSinceNow > -3600 } ?? false
        if isAsked { stops.removeAll { !missing.contains($0.id) } }
        // Without stops nothing is asked to the server.
        let answer = try await backend.places(of: stops)
        try Task.checkCancellation()

        var renewed: [(SavedStop, Place)] = []
        for (stop, place) in zip(stops, answer.places) {
            gone.remove(stop.id)
            missing.remove(stop.id)
            if let place {
                (found[stop.id], found[place.id]) = (place, place)
                if !place.stops.contains(where: { $0.id == stop.id }) { renewed.append((stop, place)) }
            } else if answer.missingFeeds.contains(stop.id.feed) {
                missing.insert(stop.id)
            } else {
                found[stop.id] = nil
                gone.insert(stop.id)
            }
        }
        if !renewed.isEmpty { write { saved in renewed.forEach { saved.renew($0, as: $1) } } }
        if !isAsked { asked = (backend.server, .now) }
    }
}

extension SavedPlacesModel.Failure {
    var text: String {
        switch self {
        case .newerVersion: String(localized: "I luoghi salvati sono di una versione più nuova dell'app. Aggiornala per usarli.")
        case .notRead: String(localized: "Non riesco a leggere i luoghi salvati.")
        case .notWritten: String(localized: "Non riesco a salvare. Forse lo spazio sul telefono è finito.")
        }
    }
}
