import Domain
import Foundation
import SwiftProtobuf
import Testing

@testable import Backend

let merano = Area(south: 46.65, west: 11.12, north: 46.69, east: 11.18)

@Test @MainActor func placesOfAnAreaOverTwoPages() async throws {
    let server = FakeServer(.recorded("places-1"), .recorded("places-2"))
    let places = try await server.client.places(in: merano, limit: nil)

    #expect(server.methods == ["ListPlacesInBbox", "ListPlacesInBbox"])
    let first: Transitmesh_V1_ListPlacesInBboxRequest = try server.question(0)
    let second: Transitmesh_V1_ListPlacesInBboxRequest = try server.question(1)
    #expect(first.pageSize == 1000)
    #expect(first.pageToken.isEmpty)
    #expect(!second.pageToken.isEmpty)
    #expect(second.bbox == first.bbox)

    #expect(places.count > 80)
    #expect(Set(places.map(\.id)).count == places.count)
    #expect(places.allSatisfy { merano.contains($0.coordinate) })
    let station = try #require(places.first { $0.name == "Merano" })
    #expect(station.locality == "Merano")
    #expect(station.modes.contains(.rail))
    #expect(Set(station.stops.map(\.id.feed)) == ["sta", "trenitalia"])
}

@Test func theMostImportantPlacesAreOneRequest() async throws {
    let server = FakeServer(.recorded("places-1"))
    let places = try await server.client.places(in: merano, limit: 10)
    #expect(places.count == 10)
    #expect(places[0].modes.contains(.rail))
    #expect(server.methods.count == 1)
}

@Test @MainActor func searchOfAPlace() async throws {
    let server = FakeServer(.recorded("search"))
    let near = Coordinate(latitude: 46.67, longitude: 11.15)
    let places = try await server.client.places(named: "merano", near: near, limit: 5).places

    #expect(places.count == 5)
    #expect(places[0].name == "Merano")
    let question: Transitmesh_V1_SearchStopsRequest = try server.question(0)
    #expect(question.query == "merano")
    #expect(question.near.lat == 46.67)
    #expect(question.limit == 5)
}

@Test func savedStopsFindTheirPlace() async throws {
    let found: Transitmesh_V1_SearchStopsResponse = try await message(recorded: "search")
    let server = FakeServer(
        .message(Transitmesh_V1_GetPlacesResponse.with { $0.places = [Transitmesh_V1_StopPlace(), found.places[1]] }))
    let gone = StopID(feed: "sta", stop: "gone")
    let kept = StopID(feed: found.places[1].stops[0].feedID, stop: found.places[1].stops[0].stopID)
    let places = try await server.client.places(holding: [gone, kept])
    #expect(places.map { $0?.id } == [nil, kept])
}

@Test @MainActor func whatTheServerCovers() async throws {
    let server = FakeServer(
        .message(
            Transitmesh_V1_GetInfoResponse.with {
                $0.bbox = merano.wire
                $0.timezone = "Europe/Rome"
                $0.attributions = ["OpenStreetMap contributors"]
                $0.unavailableFeeds = ["atm-milano"]
                $0.feeds = [
                    .with {
                        $0.feedID = "sta"
                        $0.validFrom = "2026-12-13"
                        $0.validTo = "2027-06-12"
                        $0.modes = [.bus, .rail]
                        $0.licence = .with { $0.name = "CC0 1.0" }
                    }
                ]
            }))
    let coverage = try await server.client.coverage()
    #expect(coverage.area == merano)
    #expect(coverage.timeZone.identifier == "Europe/Rome")
    #expect(coverage.feeds.map(\.id) == ["sta"])
    #expect(coverage.missingFeeds == ["atm-milano"])
    #expect(coverage.feeds[0].modes == [.bus, .rail])
    #expect(coverage.feeds[0].licence == Licence(name: "CC0 1.0", url: nil, attribution: ""))
}

@Test @MainActor func theSourceOfTheDataAndItsLicenceAreSeparateLinks() async throws {
    let server = FakeServer(
        .message(
            Transitmesh_V1_GetInfoResponse.with {
                $0.bbox = merano.wire
                $0.timezone = "Europe/Rome"
                $0.feeds = [
                    .with {
                        $0.feedID = "rail"
                        $0.licence.url = "https://example.org/terms"
                        $0.licence.attribution = "https://data.example.org/ · Orari, con modifiche"
                    },
                    .with {
                        $0.feedID = "bus"
                        $0.licence.url = "file:///private"
                        $0.licence.attribution = "https://user@example.org/ · Orari"
                    },
                ]
            }))
    let feeds = try await server.client.coverage().feeds
    #expect(feeds[0].licence?.directSource?.absoluteString == "https://data.example.org/")
    #expect(feeds[0].licence?.url?.absoluteString == "https://example.org/terms")
    #expect(feeds[0].licence?.attribution == "https://data.example.org/ · Orari, con modifiche")
    #expect(feeds[1].licence?.directSource == nil)
    #expect(feeds[1].licence?.url == nil)
}
