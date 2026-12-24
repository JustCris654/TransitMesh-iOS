import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

private let cell = Cell(containing: merano.center)

private func newFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: "places-\(UUID().uuidString)")
}

private func onlyFile(in folder: URL) throws -> URL {
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    #expect(files.count == 1)
    return try #require(files.first)
}

@Test func aCellIsAskedOnceAndIsThereAtTheNextLaunch() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let server = FakeServer(.recorded("places-1"), .recorded("places-2"))
    let store = PlaceStore(client: server.client, folder: folder)
    #expect(await store.saved(cell) == nil)

    async let one = store.load(cell)
    async let two = store.load(cell)
    let places = try await one
    #expect(try await two == places)
    #expect(server.methods.count == 2)  // The two pages of one question.
    #expect(places.count > 80)
    #expect(await store.saved(cell)?.places == places)

    // The next launch, without a network.
    let relaunched = PlaceStore(client: server.client, folder: folder)
    let saved = try #require(await relaunched.saved(cell))
    #expect(saved.places == places)
    #expect(saved.isFresh)

    // Eight days later.
    let date = Date(timeIntervalSinceNow: -8 * 24 * 3600)
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: onlyFile(in: folder).path())
    let old = try #require(await PlaceStore(client: server.client, folder: folder).saved(cell))
    #expect(old.places == places)
    #expect(!old.isFresh)

    // Another server has other places.
    #expect(await PlaceStore(client: FakeServer().client, folder: folder).saved(cell) == nil)
}

@Test(.timeLimit(.minutes(1))) func theNearestPlacesComeFirstAlsoFromAnOldCell() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let server = FakeServer(
        .recorded("places-1"), .recorded("places-2"), .recorded("places-1"), .recorded("places-2"), .failure(.timedOut))
    let around = Area(around: merano.center, reach: 500)
    let places = try await PlaceStore(client: server.client, folder: folder).places(in: around).places
    let distances = places.map { $0.coordinate.distance(to: merano.center) }
    #expect(places.count > 5)
    #expect(distances == distances.sorted())
    #expect(try #require(distances.last) < 500 * 2.squareRoot() + 1)

    // Eight days later the phone still answers, and asks once for the next time.
    let date = Date(timeIntervalSinceNow: -8 * 24 * 3600)
    try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: onlyFile(in: folder).path())
    let relaunched = PlaceStore(client: server.client, folder: folder)
    #expect(try await relaunched.places(in: around).places == places)
    while await relaunched.saved(cell)?.isFresh != true { try await Task.sleep(for: .milliseconds(1)) }
    #expect(try await relaunched.places(in: around).places == places)
    #expect(server.methods.count == 4)

    // Where a cell is missing nothing is said: the nearest place could be in it.
    await #expect(throws: BackendError.unreachable) {
        try await relaunched.places(in: Area(around: Coordinate(latitude: 45, longitude: 9), reach: 500))
    }
}

@Test(.timeLimit(.minutes(1))) func anAnswerWithoutSomeFeedsIsNotFresh() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    var answer: Transitmesh_V1_ListPlacesInBboxResponse = try await message(recorded: "places-2")
    answer.unavailableFeeds = ["actv-aut"]
    let server = FakeServer(.message(answer), .recorded("places-2"))
    let store = PlaceStore(client: server.client, folder: folder)
    let places = try await store.load(cell)
    #expect(!places.isEmpty)
    // Now, and at the next launch.
    for store in [store, PlaceStore(client: server.client, folder: folder)] {
        let saved = try #require(await store.saved(cell))
        #expect(saved.places == places)
        #expect(!saved.isFresh)
    }

    // A place that is not in the list can be one of those that are missing, until the feed is back.
    let around = Area(around: merano.center, reach: 500)
    #expect(try await !store.places(in: around).isWhole)
    while try await !store.places(in: around).isWhole { try await Task.sleep(for: .milliseconds(1)) }
    #expect(server.methods.count == 2)
}

@Test func aBrokenFileIsAskedAgain() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let server = FakeServer(.recorded("places-2"), .recorded("places-2"))
    let places = try await PlaceStore(client: server.client, folder: folder).load(cell)
    let file = try onlyFile(in: folder)

    for content in [try Data(contentsOf: file).dropLast(7), Data("TransitMesh places 0\n".utf8), Data()] {
        try content.write(to: file)
        #expect(await PlaceStore(client: server.client, folder: folder).saved(cell) == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path()))
    }
    #expect(try await PlaceStore(client: server.client, folder: folder).load(cell) == places)
    #expect(try onlyFile(in: folder) == file)
}

@Test func aFailureLeavesTheCellAsItWas() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let server = FakeServer(.failure(.notConnectedToInternet), .recorded("places-2"), .failure(.timedOut))
    let store = PlaceStore(client: server.client, folder: folder)
    await #expect(throws: BackendError.offline) { try await store.load(cell) }
    #expect(await store.saved(cell) == nil)
    let places = try await store.load(cell)
    await #expect(throws: BackendError.unreachable) { try await store.load(cell) }
    #expect(await store.saved(cell)?.places == places)
}

@Test(.timeLimit(.minutes(1))) func theRequestStopsWhenNobodyWaits() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let server = FakeServer(.silence, .recorded("places-2"))
    let store = PlaceStore(client: server.client, folder: folder)
    let first = Task { try await store.load(cell) }
    try await server.waitForRequests(1)
    let second = Task { try await store.load(cell) }
    while await store.requests[cell]?.callers.count != 2 { try await Task.sleep(for: .milliseconds(1)) }

    // The first one leaves at once, though the server is silent and the second one goes on waiting.
    first.cancel()
    await #expect(throws: CancellationError.self) { try await first.value }
    #expect(server.cancelled == 0)
    second.cancel()
    await #expect(throws: CancellationError.self) { try await second.value }
    try await server.waitForCancelled(1)

    #expect(try await !store.load(cell).isEmpty)
}

@Test func aPlaceOnTheBorderBelongsToOneCell() async throws {
    let folder = newFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    // The same answer for the cell and for its neighbours, as the bounds of a box are part of it.
    let corner = Coordinate(latitude: cell.area.south, longitude: cell.area.east)
    var place: Transitmesh_V1_StopPlace = (try await message(recorded: "search") as Transitmesh_V1_SearchStopsResponse).places[0]
    place.position = corner.wire
    let answer = FakeServer.Answer.message(Transitmesh_V1_ListPlacesInBboxResponse.with { $0.places = [place] })
    let server = FakeServer(answer, answer, answer, answer)
    let store = PlaceStore(client: server.client, folder: folder)
    var found = 0
    for (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
        found += try await store.load(Cell(x: cell.x + x, y: cell.y + y)).count
    }
    #expect(found == 1)
    for index in 0..<4 {
        let question: Transitmesh_V1_ListPlacesInBboxRequest = try server.question(index)
        #expect(try Area(question.bbox).contains(corner))
    }
}
