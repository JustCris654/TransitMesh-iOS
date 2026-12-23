import Foundation

/// What the address server finds: an address, a street, a town, a place of interest. Stops are `Place`s.
public struct Address: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// With a house number.
        case address
        case street
        /// Or a village, a district.
        case town
        /// Of public transport, which the server knows from the street map and not from a timetable.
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
    /// The part of the town, when the server knows one: Mestre in Venezia. Its borders are rough.
    public var district: String?
    /// The town, as in `Place`. `nil` when it is the name itself.
    public var locality: String?
    /// Two letters.
    public var province: String?
    /// Of a street or a town, a point in its middle.
    public var coordinate: Coordinate

    public init(
        kind: Kind, name: String, district: String? = nil, locality: String? = nil, province: String? = nil,
        coordinate: Coordinate
    ) {
        self.kind = kind
        self.name = name
        self.district = district
        self.locality = locality
        self.province = province
        self.coordinate = coordinate
    }
}

extension [Address] {
    /// Each thing once, and no town before the streets when the text looks like an address.
    package func tidied(for text: String) -> [Address] {
        var once: [Address] = []
        for address in self where !once.contains(where: address.repeats) { once.append(address) }
        guard text.looksLikeAddress else { return once }
        return once.filter { $0.kind != .town } + once.filter { $0.kind == .town }
    }
}

extension Address {
    /// The server has a long street in pieces, a street of Alto Adige with its two names in either order, a district as
    /// two kinds of area, a stop for each quay. House numbers it compares by itself: here 1/10 would be 10/1.
    fileprivate func repeats(_ other: Address) -> Bool {
        let vague: Set<Kind> = [.street, .town, .place]
        guard kind != .address, kind == other.kind || vague.isSuperset(of: [kind, other.kind]),
            Set(name.nameWords) == Set(other.name.nameWords)
        else { return false }
        func town(_ address: Address) -> [[String]?] {
            [address.district, address.locality, address.province].map { $0?.nameWords }
        }
        return coordinate.distance(to: other.coordinate) < 1000
            || kind == other.kind && [.street, .town].contains(kind) && town(self) == town(other)
    }
}
