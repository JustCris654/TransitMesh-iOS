import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

private let rialto = place("Rialto", in: "Venezia", 45.43758, 12.33556, id: "5038")
private let casa = Address(
    kind: .address, name: "Via Piave 12", district: "Mestre", locality: "Venezia", province: "VE",
    coordinate: Coordinate(latitude: 45.49072, longitude: 12.2354))

@Test func recentsAreShortAndNeverRepeat() {
    var saved = SavedPlaces()
    for number in 1...60 {
        saved.remember(.stop(SavedStop(place("Fermata \(number)", in: "Roma", 41.9, 12.5, id: "\(number)"))))
    }
    #expect(saved.recents.count == 50)
    #expect(saved.recents.first?.name == "Fermata 60" && saved.recents.last?.name == "Fermata 11")

    saved.remember(.stop(SavedStop(rialto)))
    saved.remember(.address(casa))
    // Another quay is the main stop now, and another source has the house a little further, with another spelling.
    let quay = place("RIALTO \"A\"", in: "Venezia", 45.43698, 12.33454, id: "5166")
    var again = casa
    again.name = "via piave, 12"
    again.coordinate.latitude += 0.0002
    saved.remember(.stop(SavedStop(quay)))
    saved.remember(.address(again))
    #expect(saved.recents.prefix(3).map(\.name) == ["via piave, 12", "RIALTO \"A\"", "Fermata 60"])
    // The hotel next to the stop is not the stop, the next house is not the house.
    saved.remember(.address(Address(kind: .hotel, name: "Rialto", coordinate: rialto.coordinate)))
    again.name = "Via Piave 12/D"
    saved.remember(.address(again))
    #expect(saved.recents.prefix(4).map(\.name) == ["Via Piave 12/D", "Rialto", "via piave, 12", "RIALTO \"A\""])
    // The server gives the nearest piece of a long street.
    var street = Address(
        kind: .street, name: "Viale Monza", locality: "Milano", province: "MI",
        coordinate: Coordinate(latitude: 45.49114, longitude: 9.21813))
    saved.remember(.address(street))
    street.coordinate = Coordinate(latitude: 45.5221, longitude: 9.22748)
    saved.remember(.address(street))
    #expect(saved.recents.prefix(2) == [.address(street), .address(again)])
    saved.forget(.address(street))
    // A tap on the map at the same door, one on the lawn behind the house, then two at one place in the fields.
    let lawn = Coordinate(latitude: again.coordinate.latitude + 0.001, longitude: again.coordinate.longitude)
    let field = Coordinate(latitude: 45.7, longitude: 11.05)
    saved.remember(.point(again.coordinate, near: again))
    saved.remember(.point(lawn, near: again))
    saved.remember(.point(field, near: nil))
    saved.remember(.point(Coordinate(latitude: 45.7002, longitude: 11.05), near: nil))
    #expect(saved.recents.prefix(4).map(\.name) == [nil, "Via Piave 12/D", "Via Piave 12/D", "Rialto"])

    saved.forget(.point(Coordinate(latitude: 45.7002, longitude: 11.05), near: nil))
    #expect(saved.recents.first == .point(lawn, near: again))
    saved.forgetRecents()
    #expect(saved.recents.isEmpty)
}

@Test func aFavoriteThatIsGoneWithANewTimetable() async throws {
    var saved = SavedPlaces()
    let old = place("Merano, Stazione", in: "Merano", 46.6731, 11.149, id: "old")
    for favorite in [rialto, old, rialto] { saved.setFavorite(favorite, true) }
    saved.home = .stop(SavedStop(old))
    #expect(saved.favorites.map(\.name) == ["Rialto", "Merano, Stazione"])

    // At the very position of the stop of the other direction, 7 metres from its own.
    let terme = place("Merano, Terme Dir. Periferia", in: "Merano", 46.668572, 11.159154, id: "also old")

    // The backend knows the first one, and has other stops around the position of the second.
    let found: Transitmesh_V1_SearchStopsResponse = try await message(recorded: "search")
    let known = Transitmesh_V1_GetPlacesResponse.with { $0.places = [found.places[1], .init(), .init()] }
    let pages = [FakeServer.Answer.recorded("places-1"), .recorded("places-2")]
    let server = FakeServer(.message(known), pages[0], pages[1], pages[0], pages[1])
    let (places, missingFeeds) = try await server.client.places(of: saved.favorites + [SavedStop(terme)])
    #expect(missingFeeds.isEmpty)
    #expect(places[2]?.name == "Merano, Terme Dir. Periferia")
    let question: Transitmesh_V1_ListPlacesInBboxRequest = try server.question(1)
    #expect(try Area(question.bbox).contains(old.coordinate))
    let now = try #require(places[1])
    // The station: another name, the same position.
    #expect(now.name == "Merano" && now.modes.contains(.rail))

    #expect(!saved.isFavorite(now))
    // Another platform, which was a place of its own.
    let platform = try #require(now.stops.last)
    #expect(platform.id != now.id)
    saved.favorites.append(
        SavedStop(Place(name: "Binario", coordinate: now.coordinate, modes: [.rail], stops: [platform], lineCount: 1)))
    saved.renew(saved.favorites[1], as: now)
    #expect(saved.isFavorite(now))
    #expect(saved.home == .stop(SavedStop(now)))
    #expect(saved.favorites.map(\.id) == [rialto.id, now.id])
    saved.setFavorite(now, false)
    #expect(saved.favorites.map(\.name) == ["Rialto"])
}

/// Its stops come back with the feed: another stop near by must not take their place.
@Test func aFavoriteOfAMissingFeed() async throws {
    var none = Transitmesh_V1_GetPlacesResponse.with { $0.places = [.init()] }
    var near: Transitmesh_V1_ListPlacesInBboxResponse = try await message(recorded: "places-2")
    let place = try Place(near.places[0])
    var saved = SavedStop(place)
    saved.id = StopID(feed: "missing", stop: "1")
    let complete = FakeServer(.message(none), .message(near))
    #expect(try await complete.client.places(of: [saved]).places == [place])
    near.unavailableFeeds = ["missing"]
    // One answer says it for all the stops of the feed.
    var other = saved
    other.id.stop = "2"
    none.places.append(.init())
    let server = FakeServer(.message(none), .message(near))
    let answer = try await server.client.places(of: [saved, other])
    // Not gone: to be asked again.
    #expect(answer.places == [nil, nil] && answer.missingFeeds == ["missing"])
}

@Test func whatIsSavedIsThereAtTheNextLaunch() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "saved-\(UUID())/deep")
    defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
    func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    }
    #expect(try SavedPlacesFile(folder: folder).read() == SavedPlaces())
    let saved = try SavedPlacesFile(folder: folder).update {
        $0.setFavorite(rialto, true)
        $0.home = .address(casa)
        $0.work = .point(casa.coordinate, near: nil)
        $0.remember(.stop(SavedStop(rialto)))
        $0.remember(.point(rialto.coordinate, near: casa))
    }
    #expect(saved.recents.count == 2)
    #expect(try SavedPlacesFile(folder: folder).read() == saved)
    let file = try #require(try files().first)

    // Not readable now, as before the first unlock of the phone: a change must not start from nothing.
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path())
    #expect(throws: CocoaError.self) { try SavedPlacesFile(folder: folder).update { $0.home = nil } }
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path())
    #expect(try SavedPlacesFile(folder: folder).read() == saved)

    let newer = Data(#"{"version":2,"places":"in another form"}"#.utf8)
    try newer.write(to: file)
    #expect(throws: SavedPlacesFile.NewerVersion.self) { try SavedPlacesFile(folder: folder).read() }
    #expect(throws: SavedPlacesFile.NewerVersion.self) { try SavedPlacesFile(folder: folder).update { $0.home = nil } }
    #expect(try Data(contentsOf: file) == newer)

    let broken = Data(#"{"version":1,"places":{"favorites":[{"na"#.utf8)
    try broken.write(to: file)
    let restarted = try SavedPlacesFile(folder: folder).update { $0.setFavorite(rialto, true) }
    #expect(restarted.favorites.count == 1 && restarted.home == nil)
    #expect(try SavedPlacesFile(folder: folder).read() == restarted)
    let aside = try files().filter { $0.lastPathComponent != file.lastPathComponent }
    #expect(try aside.map { try Data(contentsOf: $0) } == [broken])
}

/// A file of the first version, as it is on the phones: when this test fails, raise the version and read the old form.
@Test func aFileOfTheFirstVersion() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "saved-\(UUID())")
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let stop = """
        {"id": {"feed": "test", "stop": "5038"}, "name": "Rialto", "locality": "Venezia", "modes": ["bus"],
         "coordinate": {"latitude": 45.43758, "longitude": 12.33556}}
        """
    let address = """
        {"kind": "address", "name": "Via Piave 12", "isStreetOnly": false,
         "district": "Mestre", "locality": "Venezia", "province": "VE",
         "coordinate": {"latitude": 45.49072, "longitude": 12.2354}}
        """
    let point = """
        {"latitude": 45.7, "longitude": 11.05}
        """
    let content = """
        {"version": 1, "places": {
            "favorites": [\(stop)],
            "home": {"address": {"_0": \(address)}},
            "recents": [
                {"stop": {"_0": \(stop)}},
                {"point": {"_0": \(point), "near": \(address)}},
                {"point": {"_0": \(point)}}
            ]
        }}
        """
    try Data(content.utf8).write(to: folder.appending(path: "saved-places.json"))

    let saved = try SavedPlacesFile(folder: folder).read()
    let field = Coordinate(latitude: 45.7, longitude: 11.05)
    #expect(saved.favorites == [SavedStop(rialto)])
    #expect(saved.home == .address(casa) && saved.work == nil)
    #expect(saved.recents == [.stop(SavedStop(rialto)), .point(field, near: casa), .point(field, near: nil)])
}
