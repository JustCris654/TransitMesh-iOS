import Backend
import Domain
import Foundation
import Testing

private let mestre = Coordinate(latitude: 45.4822, longitude: 12.2318)

@Test func aHouseNumberInATown() async throws {
    let server = FakeServer(.recordedAddresses("addresses-number"))
    let addresses = try await server.addresses.addresses(
        named: "via piave,12 mestre ", near: mestre, within: Area(south: 36.4, west: 6.6, north: 47.1, east: 18.6))

    let question = server.parameters(0)
    #expect(server.requests[0].url?.path() == "/v1/autocomplete")
    #expect(question["text"] == "via piave,12 mestre ")
    #expect(question["lang"] == "it")
    #expect(question["focus.point.lat"] == "45.48" && question["focus.point.lon"] == "12.23")
    // Only where a journey can be planned.
    let sides = ["min_lat", "min_lon", "max_lat", "max_lon"].map { question["boundary.rect.\($0)"] }
    #expect(sides == ["36.4", "6.6", "47.1", "18.6"])
    // Without this no answer says what a place is.
    #expect(question["categories"] == "")

    let first = try #require(addresses.first)
    #expect(first.kind == .address)
    #expect(first.name == "Via Piave 12")
    #expect([first.district, first.locality, first.province] == ["Mestre", "Venezia", "VE"])
    #expect(first.coordinate.distance(to: mestre) < 1100)
    let second = try #require(addresses.first { $0.name == "Via Mestre 12" })
    #expect(second.district == nil && second.locality?.lowercased() == "san donà di piave")
    // They stand in for a number that the server does not know.
    #expect(addresses.filter(\.isStreetOnly).map(\.name) == ["Via Piave", "Via Mestre"])
}

@Test func aTownDoesNotHideTheStreet() async throws {
    let server = FakeServer(.recordedAddresses("addresses-german"))
    let addresses = try await server.addresses.addresses(named: "bahnhofstrasse meran", near: nil, within: nil)

    let question = server.parameters(0)
    #expect(question["focus.point.lat"] == nil && question["boundary.rect.min_lat"] == nil)
    // The server has the town first.
    #expect(addresses.last?.kind == .town && addresses.last?.name == "Merano" && addresses.last?.locality == nil)
    #expect(addresses.filter { $0.kind == .town }.count == 1)
    #expect(addresses.contains { $0.kind == .street && $0.name == "Bahnhofstraße - Via Stazione" && $0.locality == "Egna" })
    #expect(!addresses.contains { $0.isStreetOnly })

    // Unless the text is the name of the town.
    let town = Address(kind: .town, name: "Campo Tures", coordinate: mestre)
    let street = Address(kind: .street, name: "Via Campo Tures", coordinate: mestre)
    #expect([town, street].tidied(for: "campo tur") == [town, street])
    #expect([town, street].tidied(for: "via campo tures") == [street, town])
}

@Test func theStationOfTheListIsNotRepeatedAmongTheAddresses() async throws {
    let server = FakeServer(.recordedAddresses("addresses-station"))
    let addresses = try await server.addresses.addresses(named: "roma san pietro", near: nil, within: nil)
    let shown = addresses.without([place("ROMA S.PIETRO", in: "Roma", 41.89602, 12.4545)])
    let leftOut = addresses.filter { !shown.contains($0) }
    #expect(Set(leftOut.map(\.name)) == ["Stazione di Roma San Pietro", "Roma San Pietro", "Stazione San Pietro"])
    #expect(shown.contains { $0.kind == .worship } && shown.contains { $0.kind == .hotel })
    // The bus stop of another town takes nothing away.
    #expect(addresses.without([place("San Pietro", in: "Trieste", 45.66, 13.77)]) == addresses)
}

@Test func aRegionIsNoPlaceToGo() async throws {
    let region = """
        {"geometry":{"coordinates":[11.87,45.65]},"properties":{"layer":"macroregion","name":"Veneto"}}
        """
    let code = """
        {"geometry":{"coordinates":[11.16,46.67]},
         "properties":{"layer":"postalcode","name":"39012","localadmin":"Merano","region_a":"BZ"}}
        """
    func found(_ features: String) async throws -> [Address] {
        let body = Data(#"{"features":[\#(features)]}"#.utf8)
        return try await FakeServer(.http(status: 200, type: "application/json", body: body))
            .addresses.addresses(named: "39012", near: nil, within: nil)
    }
    #expect(try await found(region).isEmpty)
    // A postal code stands for its town.
    let town = Address(
        kind: .town, name: "39012", locality: "Merano", province: "BZ",
        coordinate: Coordinate(latitude: 46.67, longitude: 11.16))
    #expect(try await found("\(region),\(code)") == [town])
}

/// Names and positions of the real servers.
@Test(arguments: [
    // What a traveller would read as the stop.
    (Address.Kind.office, "Milano Stazione Centrale", 45.48627, 9.20634, "MILANO CENTRALE", "Milano", 45.48634, 9.20454, true),
    (.stop, "Bahnhof Staben - Stazione di Stava", 46.64646, 10.9723, "Stava", "Naturno", 46.64663, 10.97235, true),
    (.stop, "Stazione di Attigliano-Bomarzo", 42.51794, 12.29466, "ATTIGLIANO", "Attigliano", 42.51796, 12.29477, true),
    (.place, "Stazione Tiburtina", 41.909, 12.52752, "ROMA, Stazione Tiburtina FS", "Roma", 41.90961, 12.52756, true),
    (.street, "Ferrovia", 45.44106, 12.32212, "Ferrovia \"A\"", "Venezia", 45.44102, 12.32221, true),
    (.place, "Cordusio", 45.46545, 9.18626, "CORDUSIO", "Milano", 45.46548, 9.18628, true),
    // What only has its name, or is not so near.
    (.street, "Piazza Duomo", 45.66618, 12.24244, "PIAZZA DUOMO", "Treviso", 45.66651, 12.24297, false),
    (.hotel, "Principe", 44.41615, 8.92024, "Genova Piazza Principe", "Genova", 44.41687, 8.9217, false),
    (.culture, "Colosseo", 41.89086, 12.49264, "Colosseo", "Roma", 41.89122, 12.4916, false),
    (.office, "Municipio di Marcon", 45.55449, 12.29823, "Marcon Municipio", "Marcon", 45.5542, 12.29916, false),
    (.place, "Cimitero di Gardolo", 46.1068, 11.10497, "Gardolo \"Cimitero\"", "Trento", 46.10642, 11.10564, false),
    (.place, "FS Park Milano Centrale P1", 45.48556, 9.20296, "stazione centrale m2 m3", "Milano", 45.48625, 9.20208, false),
    (.place, "Stazione Termini", 41.9033, 12.5002, "Termini", "Roma", 41.90108, 12.50003, false),
])
func nearlyTheSame(
    kind: Address.Kind, name: String, latitude: Double, longitude: Double, stop: String, town: String,
    stopLatitude: Double, stopLongitude: Double, isLeftOut: Bool
) {
    let address = Address(
        kind: kind, name: name, locality: town, coordinate: Coordinate(latitude: latitude, longitude: longitude))
    #expect([address].without([place(stop, in: town, stopLatitude, stopLongitude)]).isEmpty == isLeftOut)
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
    // A house of two sources, the one next to it, one in another town.
    let houses = [
        found(.address, "Bahnhofstraße - Via Stazione 5", in: "Appiano", "BZ", (46.45521, 11.25966)),
        found(.address, "Via della Stazione 5", in: "Appiano", "BZ", (46.4552, 11.25964)),
        found(.address, "Via Stazione 5/A", in: "Appiano", "BZ", (46.4553, 11.2597)),
        found(.address, "Via Stazione 5", in: "Terlano", "BZ", (46.51026, 11.27442)),
    ]
    #expect(houses.tidied(for: "bahnhofstrasse 5") == [houses[0], houses[2], houses[3]])
    // A car park with the name of its quarter.
    let quarter = found(.town, "Trastevere", in: "Roma", "RM", (41.88877, 12.46663))
    let carPark = found(.place, "Trastevere", in: "Roma", "RM", (41.88384, 12.47123))
    let church = found(.worship, "Santa Maria in Trastevere", in: "Roma", "RM", (41.88948, 12.46942))
    #expect([carPark, church, quarter].tidied(for: "trastevere") == [quarter, church])
    #expect([quarter, church, carPark].tidied(for: "trastevere") == [quarter, church])
    // A district of two sources, far apart.
    var marghera = found(.town, "Marghera", in: "Venezia", "VE", (45.45111, 12.22389))
    let other = marghera
    marghera.district = "Mestre"
    marghera.coordinate = Coordinate(latitude: 45.46809, longitude: 12.22327)
    #expect([marghera, other].tidied(for: "marghera") == [marghera])
    // Two towns, and a chain of shops.
    let others = [
        found(.town, "Samone", in: nil, "TN", (46.0797, 11.5222)), found(.town, "Samone", in: nil, "TO", (45.4497, 7.8436)),
        found(.shop, "Coop", in: "Venezia", "VE", (45.49, 12.24)), found(.shop, "Coop", in: "Venezia", "VE", (45.486, 12.24)),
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
    #expect(server.parameters(0)["boundary.circle.radius"] == "0.05")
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
    await #expect(throws: error) { try await FakeServer(answer).addresses.addresses(named: "roma", near: nil, within: nil) }
}

@Test(arguments: [
    ("via roma", true), ("via ", true), ("Viale Monza", true), ("P.zza Duomo", true), ("p.le roma", true), ("v. manzoni", true),
    ("v.le trento", true), ("c.so como", true), ("Località Vela", true), ("fondamenta nove", true),
    ("museumstraße", true), ("Goethestr. Meran", true), ("laubengasse meran", true), ("Dante Strasse", true),
    ("San Marco 1234", true), ("rosmini, 5", true), ("cannaregio 2300/a venezia", true),
    ("Duomo M1", false), ("Mestre Centro A1", false), ("mestre 30172", false), ("Linea 2", false), ("fermata 243 duomo", false),
    // Still being typed: Viareggio, Mestre.
    ("via", false), ("mestr", false), ("viareggio", false), ("corsico", false), ("Borgo Valsugana", false),
    ("ospedale rovereto", false), ("milano centrale", false), ("", false),
])
func addressesComeFirst(text: String, isAddress: Bool) {
    #expect(text.looksLikeAddress == isAddress)
}

func place(_ name: String, in town: String, _ latitude: Double, _ longitude: Double, id: String = "1") -> Place {
    let coordinate = Coordinate(latitude: latitude, longitude: longitude)
    return Place(
        name: name, locality: town, coordinate: coordinate, modes: [.bus],
        stops: [Stop(id: StopID(feed: "test", stop: id), name: name, coordinate: coordinate)], lineCount: 1)
}
