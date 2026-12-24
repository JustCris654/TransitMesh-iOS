import Domain
import Foundation

extension SharingSystem {
    init(_ wire: Transitmesh_V1_SharingSystem) throws {
        self.init(
            id: wire.systemID, name: wire.name, modes: kept(wire.modes, Mode.init), url: wire.url.link,
            licence: wire.hasLicence ? Licence(wire.licence) : nil, area: wire.hasBbox ? try Area(wire.bbox) : nil,
            updatedAt: try wire.updatedAt.orNil.map { try ServiceTime(rfc3339: $0).instant })
    }
}

extension Rental {
    init(_ wire: Transitmesh_V1_RentalVehicle) throws {
        self.init(
            systemID: wire.systemID, systemName: wire.systemName, mode: try Mode(wire.mode), vehicleID: wire.vehicleID.orNil,
            isMotorized: wire.motorized, range: wire.hasRangeM ? Int(wire.rangeM) : nil,
            link: wire.iosURL.link ?? wire.webURL.link, price: wire.price.contains(where: \.isNumber) ? wire.price : nil)
    }
}

extension SharedVehicle {
    init(_ wire: Transitmesh_V1_SharedVehicle) throws {
        guard wire.hasRental else { throw BackendError.broken("shared vehicle without rental") }
        self.init(coordinate: try Coordinate(lat: wire.lat, lon: wire.lon), rental: try Rental(wire.rental))
    }
}

extension SharingStation {
    init(_ wire: Transitmesh_V1_SharingStation) throws {
        self.init(
            id: ID(system: wire.systemID, station: wire.stationID), name: wire.name,
            coordinate: try Coordinate(lat: wire.lat, lon: wire.lon),
            available: Dictionary(kept(wire.vehicles) { (try Mode($0.mode), Int($0.count)) }, uniquingKeysWith: +),
            freeDocks: wire.hasFreeDocks ? Int(wire.freeDocks) : nil, isRenting: wire.isRenting, isReturning: wire.isReturning)
    }
}
