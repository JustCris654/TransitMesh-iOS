import Domain
import SwiftUI

// Where a vehicle is, in words: as the map draws it at that moment.

extension VehicleMotion {
    var place: Place { place(at: .now) }

    /// Who does not want moving things sees the last position at once.
    func place(at now: Date) -> Place { place(at: now, jumps: UIAccessibility.isReduceMotionEnabled) }

    /// "Posizione di 40 s fa".
    func age(at now: Date) -> String {
        String(localized: "Posizione di \(Texts.age(of: place(at: now).measuredAt, now: now))")
    }

    func isLost(at now: Date) -> Bool { now.timeIntervalSince(vehicle.measuredAt) > Vehicle.lostAge }
}
