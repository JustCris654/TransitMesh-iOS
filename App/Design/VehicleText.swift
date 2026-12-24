import Domain
import SwiftUI

// Where a vehicle is, in words: as the map draws it at that moment.

/// The age of its position, which goes on.
struct VehicleAge: View {
    let motion: VehicleMotion

    var body: some View {
        Ticking { now in Text(motion.age(at: now)) }.monospacedDigit()
    }
}

extension VehicleMotion {
    var place: Place { place(at: .now) }

    /// Who does not want moving things sees the last position at once.
    func place(at now: Date) -> Place { place(at: now, jumps: UIAccessibility.isReduceMotionEnabled) }

    func nextStop(at now: Date) -> Int? { nextStop(at: now, jumps: UIAccessibility.isReduceMotionEnabled) }

    /// "Posizione di 40 s fa".
    func age(at now: Date, isSpoken: Bool = false) -> String {
        String(localized: "Posizione di \(Texts.age(of: place(at: now).measuredAt, now: now, isSpoken: isSpoken))")
    }

    func isLost(at now: Date) -> Bool { now.timeIntervalSince(vehicle.measuredAt) > Vehicle.lostAge }
}
