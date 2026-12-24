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

    /// The places of the saved stops now, by their id. Of those that the backend does not have now there is none.
    private(set) var found: [StopID: Place] = [:]
    @ObservationIgnored private var foundOn: URL?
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

    /// Asks once for each server where the saved stops are now, and renews those that are gone with a new timetable.
    func findStops(with backend: BackendClient) async throws {
        guard isRead, foundOn != backend.server else { return }
        let ends = [places.home, places.work].compactMap(\.self) + places.recents
        var stops = places.favorites
        for case .stop(let stop) in ends where !stops.contains(where: { $0.id == stop.id }) { stops.append(stop) }
        let now = stops.isEmpty ? [] : try await backend.places(of: stops).places
        try Task.checkCancellation()

        let pairs = zip(stops, now).compactMap { stop, place in place.map { (stop, $0) } }
        // Not instead of the others: a stop can become a favourite while the answer is on its way.
        for (_, place) in pairs { found[place.id] = place }
        for (stop, place) in pairs where place.stops.contains(where: { $0.id == stop.id }) { found[stop.id] = place }
        let gone = pairs.filter { found[$0.0.id] == nil }
        if !gone.isEmpty { write { saved in gone.forEach { saved.renew($0, as: $1) } } }
        foundOn = backend.server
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
