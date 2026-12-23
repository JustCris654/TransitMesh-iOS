import Backend
import Domain
import Foundation
import Testing

private let mestre = Coordinate(latitude: 45.4822, longitude: 12.2318)

@Test func aHouseNumberInATown() async throws {
    let server = FakeServer(.recordedAddresses("addresses-number"))
    let addresses = try await server.addresses.addresses(named: "via piave,12 mestre ", near: mestre)

    let question = server.parameters(0)
    #expect(server.requests[0].url?.path() == "/v1/autocomplete")
    #expect(question["text"] == "via piave,12 mestre ")
    #expect(question["lang"] == "it")
    #expect(question["focus.point.lat"] == "45.48" && question["focus.point.lon"] == "12.23")
    #expect(question["layers"]?.split(separator: ",").contains("address") == true)

    let first = try #require(addresses.first)
    #expect(first.kind == .address)
    #expect(first.name == "Via Piave 12")
    #expect([first.district, first.locality, first.province] == ["Mestre", "Venezia", "VE"])
    #expect(first.coordinate.distance(to: mestre) < 1100)
    // Its municipality is written "San Donà Di Piave".
    #expect(addresses.contains { $0.name == "Via Mestre 12" && $0.district == nil && $0.locality == "San Donà di Piave" })
}

@Test func aTownDoesNotHideTheStreet() async throws {
    let server = FakeServer(.recordedAddresses("addresses-german"))
    let addresses = try await server.addresses.addresses(named: "bahnhofstrasse meran", near: nil)

    let question = server.parameters(0)
    // The house numbers would fill the list.
    #expect(question["layers"]?.contains("address") == false)
    #expect(question["focus.point.lat"] == nil)
    // The server has the town first.
    #expect(addresses.last?.kind == .town && addresses.last?.name == "Merano" && addresses.last?.locality == nil)
    #expect(addresses.filter { $0.kind == .town }.count == 1)
    #expect(addresses.contains { $0.kind == .street && $0.name == "Bahnhofstraße - Via Stazione" && $0.locality == "Egna" })
}

/// The street map has a long street in pieces, and the names of Alto Adige in either order.
@Test func whatReadsTheSameIsThereOnce() {
    func found(_ kind: Address.Kind, _ name: String, in town: String?, _ province: String, _ point: (Double, Double)) -> Address {
        Address(
            kind: kind, name: name, locality: town, province: province,
            coordinate: Coordinate(latitude: point.0, longitude: point.1))
    }
    let streets = [
        found(.street, "Freiheitsstraße - Corso della Libertà", in: "Merano", "BZ", (46.6716, 11.1561)),
        found(.street, "Corso della Libertà - Freiheitsstraße", in: "Merano", "BZ", (46.671, 11.1575)),
        found(.street, "Via Novara", in: "Milano", "MI", (45.4731, 9.1165)),
        found(.street, "Via Novara", in: "Milano", "MI", (45.4785, 9.0802)),
        found(.street, "Via Novara", in: "Settimo Milanese", "MI", (45.477, 9.055)),
    ]
    #expect(streets.tidied(for: "via novara").map(\.locality) == ["Merano", "Milano", "Settimo Milanese"])
    // Two towns, and a chain of shops.
    let others = [
        found(.town, "Samone", in: nil, "TN", (46.0797, 11.5222)), found(.town, "Samone", in: nil, "TO", (45.4497, 7.8436)),
        found(.shop, "Coop", in: "Venezia", "VE", (45.49, 12.24)), found(.shop, "Coop", in: "Venezia", "VE", (45.47, 12.21)),
    ]
    #expect(others.tidied(for: "samone") == others)
}

@Test func theNameOfAPointOfTheMap() async throws {
    let empty = Data(#"{"type":"FeatureCollection","features":[]}"#.utf8)
    let server = FakeServer(
        .recordedAddresses("address-at"), .http(status: 200, type: "application/json", body: empty))
    let point = Coordinate(latitude: 45.4907, longitude: 12.2355)
    let address = try await server.addresses.address(at: point)
    #expect(address?.name == "Via Piave 11")
    #expect(server.requests[0].url?.path() == "/v1/reverse")
    #expect(server.parameters(0)["point.lat"] == "45.4907" && server.parameters(0)["point.lon"] == "12.2355")
    // In the middle of the sea.
    #expect(try await server.addresses.address(at: Coordinate(latitude: 45.3, longitude: 12.9)) == nil)
}

@Test(arguments: [
    (FakeServer.Answer.failure(.notConnectedToInternet), BackendError.offline),
    (.failure(.cannotConnectToHost), .unreachable),
    (.http(status: 200, type: "text/html", body: Data("<h1>Welcome</h1>".utf8)), .unreachable),
    // Its database does not answer.
    (.http(status: 502, type: "application/json", body: Data(#"{"features":[]}"#.utf8)), .unreachable),
    (.http(status: 404, type: "application/json", body: Data("{}".utf8)), .unsupported),
    (.http(status: 400, type: "application/json", body: Data("{}".utf8)), .broken("status 400")),
    // A street without a position.
    (
        .http(
            status: 200, type: "application/json",
            body: Data(#"{"features":[{"properties":{"layer":"street","name":"Via Piave"}}]}"#.utf8)),
        .broken("no good Feature")
    ),
])
func failuresOfTheAddresses(answer: FakeServer.Answer, error: BackendError) async {
    await #expect(throws: error) { try await FakeServer(answer).addresses.addresses(named: "roma", near: nil) }
}

@Test(arguments: [
    ("via roma", true), ("via ", true), ("Viale Monza", true), ("P.zza Duomo", true), ("p.le roma", true), ("v. manzoni", true),
    ("v.le trento", true), ("c.so como", true), ("Località Vela", true), ("fondamenta nove", true),
    ("museumstraße", true), ("Goethestr. 5", true), ("laubengasse meran", true), ("Dante Strasse", true),
    ("San Marco 1234", true), ("rosmini, 5", true), ("cannaregio 2300/a venezia", true),
    ("Duomo M1", false), ("Mestre Centro A1", false), ("Linea 2", false), ("fermata 243 duomo", false),
    // Still being typed: Viareggio.
    ("via", false), ("viareggio", false), ("corsico", false), ("Borgo Valsugana", false), ("ospedale rovereto", false),
    ("milano centrale", false), ("", false),
])
func addressesComeFirst(text: String, isAddress: Bool) {
    #expect(text.looksLikeAddress == isAddress)
}
