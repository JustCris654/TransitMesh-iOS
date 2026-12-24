import Domain
import Foundation
import SwiftProtobuf

extension OwnVehicle {
    func wire(for uses: Set<Use>) -> Transitmesh_V1_OwnVehicle {
        .with {
            $0.mode = mode.wire
            // Who has left it wants to go home with it, whatever else they do with it when they have it.
            $0.uses = Use.allCases.filter(parked == nil ? uses.contains : uses.union([.park]).contains).map(\.wire)
            $0.maxRideS = UInt32(clamping: maxRide)
            if let parked {
                $0.parkedAt = parked.coordinate.wire
                if let id = parked.parkingID { $0.parkingID = id }
            }
        }
    }
}

extension OwnVehicle.Use {
    /// `nil` for none, and for one that the app does not know.
    init?(_ wire: Transitmesh_V1_OwnVehicle.Use) {
        switch wire {
        case .wholeWay: self = .wholeWay
        case .park: self = .park
        case .onBoard, .unspecified, .UNRECOGNIZED: return nil
        }
    }

    fileprivate var wire: Transitmesh_V1_OwnVehicle.Use {
        switch self {
        case .wholeWay: .wholeWay
        case .park: .park
        }
    }
}

extension [Mode: Set<OwnVehicle.Use>] {
    /// Without what the app does not know.
    init(_ wire: Transitmesh_V1_GetInfoResponse) {
        let vehicles = kept(wire.ownVehicles) { (try Mode($0.mode), Set($0.uses.compactMap(OwnVehicle.Use.init))) }
        self.init(vehicles.filter { Mode.own.contains($0.0) && !$0.1.isEmpty }, uniquingKeysWith: { $0.union($1) })
    }
}

extension OwnRide {
    /// `points`: those of the path of the leg.
    init(_ wire: Transitmesh_V1_Leg, points: Int) throws {
        let mode = try Mode(wire.mode)
        guard Mode.own.contains(mode) else { throw BackendError.broken("own \(mode)") }
        self.init(
            mode: mode, taking: Int(wire.ownVehicle.takeS), leaving: Int(wire.ownVehicle.leaveS),
            pushed: kept(wire.ownVehicle.pushed) {
                guard $0.startIndex <= $0.endIndex, $0.endIndex < points else { throw BackendError.broken("pushed off the path") }
                return Int($0.startIndex)...Int($0.endIndex)
            }, steps: wire.steps.map(WalkStep.init))
    }
}

extension Parking {
    init(_ wire: Transitmesh_V1_Parking) {
        self.init(
            id: wire.parkingID.orNil, kind: Kind(wire.kind), isCovered: wire.hasCovered ? wire.covered : nil,
            isSupervised: wire.hasSupervised ? wire.supervised : nil, hasFee: wire.hasFee ? wire.fee : nil,
            capacity: wire.hasCapacity ? Int(wire.capacity) : nil, openingHours: wire.openingHours.orNil)
    }
}

extension Parking.Kind {
    fileprivate init?(_ wire: Transitmesh_V1_Parking.Kind) {
        switch wire {
        case .bicycleParking: self = .bicycles
        case .parkAndRide: self = .parkAndRide
        case .carPark: self = .carPark
        case .noneKnown: self = .noneKnown
        case .unspecified, .UNRECOGNIZED: return nil
        }
    }
}
