import Domain
import Foundation

/// The questions to the address server, a Pelias (https://github.com/pelias/documentation) with open data of Italy.
/// It is not the backend: when it does not answer, the search of stops goes on without it.
///
/// Every function throws a `BackendError`, or a `CancellationError` when its task is cancelled.
public struct AddressClient: Sendable {
    let server: URL
    let session: URLSession

    /// The shared session of the system would keep the answers on the disk: with them the position and the texts of
    /// the traveller, also after the recents are deleted.
    public init(server: URL, session: URLSession = URLSession(configuration: .ephemeral)) {
        self.server = server
        self.session = session
    }

    /// Addresses, streets, towns and places of interest for a text that someone is typing, the best ones first.
    /// The text goes as it is: a space at its end says that the last word is complete.
    @concurrent
    public func addresses(named text: String, near: Coordinate?) async throws -> [Address] {
        guard text.contains(where: { $0.isLetter || $0.isNumber }) else { return [] }
        // Asked for without a number in the text, the house numbers of one street hide everything else.
        let hasNumber = text.split { !$0.isLetter && !$0.isNumber }.contains { $0.first?.isNumber == true }
        var question = [
            "text": text,
            "layers": "street,venue,locality,localadmin,neighbourhood" + (hasNumber ? ",address" : ""),
            "size": "20",
            // Empty: all of them, and the answer says to which ones a place belongs.
            "categories": "",
        ]
        if let near {
            // About a kilometre: enough for what is near, and no more of the position leaves the phone.
            question["focus.point.lat"] = "\((near.latitude * 100).rounded() / 100)"
            question["focus.point.lon"] = "\((near.longitude * 100).rounded() / 100)"
        }
        return try await ask("v1/autocomplete", question).tidied(for: text)
    }

    /// The nearest address or street, to give a name to a point of the map. `nil`: none within 150 metres.
    @concurrent
    public func address(at point: Coordinate) async throws -> Address? {
        try await ask(
            "v1/reverse",
            [
                "point.lat": "\(point.latitude)", "point.lon": "\(point.longitude)",
                "boundary.circle.radius": "0.15",
                // Not the places of interest: the nearest one is a shop inside the station.
                "layers": "address,street",
                "size": "1",
            ]
        ).first
    }

    private func ask(_ path: String, _ question: [String: String]) async throws -> [Address] {
        let items = question.merging(["lang": "it"]) { first, _ in first }.map { URLQueryItem(name: $0, value: $1) }
        let request = URLRequest(url: server.appending(path: path).appending(queryItems: items), timeoutInterval: 10)
        return try await logged(path) {
            let (body, response) = try await session.answer(to: request)
            // The page of a proxy or of the login of a Wi-Fi is not an answer of the server.
            guard response.mimeType == "application/json" else { throw BackendError.unreachable }
            switch response.statusCode {
            case 200: return try answered(try JSONDecoder().decode(Answer.self, from: body).features, Address.init)
            // Without the answer, which repeats the text and the position: the error goes to the log.
            case 400: throw BackendError.broken("status 400")
            case 404: throw BackendError.unsupported
            default: throw BackendError.unreachable
            }
        }
    }
}

/// GeoJSON, with the properties of Pelias.
private struct Answer: Decodable {
    var features: [Feature]

    struct Feature: Decodable {
        var geometry: Geometry?
        var properties: Properties
    }

    struct Geometry: Decodable {
        /// Longitude, latitude.
        var coordinates: [Double]
    }

    struct Properties: Decodable {
        var layer: String?
        var name: String?
        var category: [String]?
        /// The town or village: Mestre.
        var locality: String?
        /// The municipality: Venezia.
        var localadmin: String?
        /// The two letters of the province.
        var regionA: String?

        enum CodingKeys: String, CodingKey {
            case layer, name, category, locality, localadmin
            case regionA = "region_a"
        }
    }
}

extension Address {
    fileprivate init(_ feature: Answer.Feature) throws {
        let properties = feature.properties
        let name = try required(properties.name, "name")
        let point = try required(feature.geometry?.coordinates, "position")
        guard point.count >= 2 else { throw BackendError.broken("position") }
        let kind = try Kind(
            layer: try required(properties.layer, "layer"), name: name, categories: Set(properties.category ?? []))

        func same(_ one: String?, _ two: String?) -> Bool { one?.nameWords == two?.nameWords }
        // Often both are the same town, and one is written better: "Breda di Piave" and "Breda Di Piave", "Scorze" and "Scorzè".
        let (village, municipality) = (properties.locality, properties.localadmin)
        let town = village?.lowercased() == municipality?.lowercased() ? village : municipality ?? village
        self.init(
            kind: kind, name: kind == .stop ? name.withoutQuay : name,
            district: same(village, town) || same(village, name) ? nil : village,
            locality: kind == .town && same(town, name) ? nil : town, province: properties.regionA,
            coordinate: try Coordinate(lat: point[1], lon: point[0]))
    }
}

extension Address.Kind {
    fileprivate init(layer: String, name: String, categories: Set<String>) throws {
        switch layer {
        case "address": self = .address
        case "street": self = .street
        case "locality", "localadmin", "neighbourhood": self = .town
        // The large squares are places of interest without a category.
        case "venue" where categories.isEmpty: self = name.isNameOfStreet ? .street : .place
        case "venue":
            // One place can have many: a hotel with its restaurant, a cathedral that is also a sight. The first one counts.
            let kinds: [(Address.Kind, Set<String>)] = [
                (.airport, ["transport:air"]),
                (.stop, ["transport:public", "transport:station", "transport:sea"]),
                (.hotel, ["accommodation"]),
                (.health, ["health"]),
                (.worship, ["religion"]),
                (.culture, ["education", "entertainment"]),
                (.shop, ["food", "retail", "nightlife"]),
                (.office, ["government"]),
            ]
            self = kinds.first { !categories.isDisjoint(with: $0.1) }?.0 ?? .place
        default: throw BackendError.broken("layer \(layer)")
        }
    }
}
