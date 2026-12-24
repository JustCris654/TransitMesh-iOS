import Domain
import SwiftUI

// What the operators of shared vehicles tell.

nonisolated extension Rental {
    /// "Bici elettrica condivisa".
    var kind: String {
        isMotorized && mode == .bicycle ? String(localized: "Bici elettrica condivisa") : mode.sharedName
    }

    /// "33 km".
    var rangeText: String? { range.map { Texts.distance(Double($0)) } }
}

nonisolated extension SharingStation {
    /// "8 posti liberi". `nil` when the operator does not say.
    var docks: String? {
        guard isReturning else { return String(localized: "Ora non accetta riconsegne") }
        return freeDocks.map { $0 == 0 ? String(localized: "Nessun posto libero") : String(localized: "\($0) posti liberi") }
    }
}

/// Opens a vehicle, or the site of who rents it.
struct OperatorButton: View {
    let name: String
    /// Of the vehicle. It can be one that only the app of the operator knows.
    let link: URL?
    let site: URL?

    @Environment(\.openURL) private var openURL
    @State private var isAppMissing = false

    var body: some View {
        if let first = link ?? site {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    open(first)
                } label: {
                    Label("Apri in \(name)", systemImage: "arrow.up.forward.app")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.borderless)
                if isAppMissing { Text("Serve l'app di \(name)").font(.footnote) }
            }
        }
    }

    private func open(_ link: URL) {
        openURL(link) { isOpen in
            guard !isOpen else { return }
            if let site, site != link { openURL(site) } else { isAppMissing = true }
        }
    }
}
