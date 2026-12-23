import Foundation

/// What the address server finds: an address, a street, a town, a place of interest. Stops are `Place`s.
public struct Address: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// With a house number.
        case address
        case street
        /// Or a village, a district, a postal code.
        case town
        /// The building of a station. The stops themselves are `Place`s: the server leaves them out.
        case stop
        case airport
        case hotel
        /// Or a restaurant, a bar.
        case shop
        /// A hospital, a doctor, a pharmacy.
        case health
        case worship
        /// A museum, a monument, a theatre, a school, a university.
        case culture
        /// A townhall, a post office, the police. The server puts here also the boards with a map of the town.
        case office
        /// Anything else, or nothing more is known.
        case place
    }

    public var kind: Kind
    public var name: String
    /// The house number in the text of the search is not known: this is only the street.
    public var isStreetOnly: Bool
    /// The part of the town, when the server knows one: Mestre in Venezia. Its borders are rough.
    public var district: String?
    /// The town, as in `Place`. `nil` when it is the name itself.
    public var locality: String?
    /// Two letters.
    public var province: String?
    /// Of a street or a town, a point in its middle.
    public var coordinate: Coordinate

    public init(
        kind: Kind, name: String, isStreetOnly: Bool = false, district: String? = nil, locality: String? = nil,
        province: String? = nil, coordinate: Coordinate
    ) {
        self.kind = kind
        self.name = name
        self.isStreetOnly = isStreetOnly
        self.district = district
        self.locality = locality
        self.province = province
        self.coordinate = coordinate
    }
}

extension [Address] {
    /// Without the stops that are already among `places`, the stops that the backend found for the same text.
    public func without(_ places: [Place]) -> [Address] {
        filter { address in !places.contains { $0.isSame(as: address) } }
    }

    /// Each thing once. When the text looks like an address no town comes before the streets, unless the text looks so
    /// because of the name of that town: "piazza armerina".
    package func tidied(for text: String) -> [Address] {
        var once: [Address] = []
        for address in self {
            if let index = once.firstIndex(where: address.repeats) {
                // The quarter, and not the car park that has its name.
                if address.kind == .town, once[index].kind != .town { once[index] = address }
            } else {
                once.append(address)
            }
        }
        guard text.looksLikeAddress else { return once }
        let towns = once.filter { $0.kind == .town && !($0.name.isNameOfStreet && $0.name.isNamed(in: text)) }
        return once.filter { !towns.contains($0) } + towns
    }
}

extension Address {
    /// Whether a list with both would seem to repeat itself.
    ///
    /// The server has a long street in pieces, a street of Alto Adige with its two names in either order, a district as
    /// two kinds of area.
    func repeats(_ other: Address) -> Bool {
        let (words, others) = (name.nameWords, other.name.nameWords)
        let distance = coordinate.distance(to: other.coordinate)
        if kind == .address, other.kind == .address {
            // One source has "Bahnhofstraße - Via Stazione 5", the other one "Via Stazione 5", at most a few steps away.
            let isPartOfOther = Set(words).isSubset(of: others) || Set(others).isSubset(of: words)
            return words == others && distance <= 150 || words.last == others.last && isPartOfOther && distance <= 30
        }
        let vague: Set<Kind> = [.street, .town, .place]
        guard kind == other.kind || vague.isSuperset(of: [kind, other.kind]), Set(words) == Set(others) else { return false }
        func town(_ address: Address) -> [[String]?] {
            // Marghera is in Mestre for one source, in Venezia for the other one.
            [kind == .town ? nil : address.district, address.locality, address.province].map { $0?.nameWords }
        }
        // Two shops of one chain can be a few streets apart.
        let reach = Set([.street, .town]).isDisjoint(with: [kind, other.kind]) ? 100.0 : 1000
        return distance < reach || kind == other.kind && [.street, .town].contains(kind) && town(self) == town(other)
    }
}

extension Place {
    /// Whether the address is this stop, or something that a traveller would read as this stop.
    ///
    /// The building of a station has a name of its own ("Bahnhof Staben - Stazione di Stava", for us "Stava"): one word in
    /// common is enough. Of what else is there, only the platforms and what has no kind go, when they have the very name
    /// of the stop. Hotels and squares stay, and the cemetery that the stop is called after.
    fileprivate func isSame(as address: Address) -> Bool {
        guard stops.contains(where: { $0.coordinate.distance(to: address.coordinate) <= 150 }) else { return false }
        let words = address.name.stopWords(in: address.locality)
        let stopNames = Set([name] + stops.map(\.name))
        let names = stopNames.map { $0.stopWords(in: locality) }
        switch address.kind {
        case .stop: return names.contains { words.isEmpty || $0.isEmpty || !$0.isDisjoint(with: words) }
        // Platforms are among the streets of the map.
        case .street: return !address.name.isNameOfStreet && names.contains(words)
        // A bicycle dock or a parking bay: it would read as the stop a second time.
        case .place where stopNames.contains { $0.nameWords == address.name.nameWords }: return true
        // "Stazione Tiburtina", the post office "Milano Stazione Centrale".
        case .place, .office: return !stationWords.isDisjoint(with: address.name.nameWords) && names.contains(words)
        case .address, .town, .airport, .hotel, .shop, .health, .worship, .culture: return false
        }
    }
}

/// What one map writes and the other does not: "Stazione Tiburtina" is "ROMA TIBURTINA".
private let stationWords: Set<String> = [
    "stazione", "staz", "autostazione", "autostaz", "fermata", "capolinea", "ferroviaria", "fs",
]

extension String {
    /// Empty for the station of the town: "Trento Autostazione".
    fileprivate func stopWords(in town: String?) -> Set<String> {
        Set(nameWords).subtracting(town?.nameWords ?? []).subtracting(stationWords)
    }
}
