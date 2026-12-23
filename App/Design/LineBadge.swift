import Domain
import SwiftUI

/// The name of a line in the colour of its operator, with the icon of its means.
struct LineBadge: View {
    let line: Line

    @ScaledMetric(relativeTo: .subheadline) private var minimumWidth = 50

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: line.symbol)
                .font(.caption2)
            if let label = line.shortLabel {
                Text(label)
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(Color(line.readableTextColor))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .frame(minWidth: minimumWidth)
        .background(Color(line.badgeColor), in: .rect(cornerRadius: 6))
        // A white line on a white panel, a black one on a black panel.
        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.2), lineWidth: 0.5) }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.spokenName)
    }
}

nonisolated extension Line {
    private static let withoutColor = LineColor(red: 0x4A, green: 0x4F, blue: 0x5A)

    var badgeColor: LineColor { color ?? Self.withoutColor }

    /// The colour of the feed when it can be read, else black or white: one of the two always reaches 4.5.
    var readableTextColor: LineColor {
        if let textColor, badgeColor.contrast(with: textColor) >= 4.5 { return textColor }
        return badgeColor.contrast(with: .white) >= 4.5 ? .white : .black
    }

    /// `label` without a word that some operators put in it: "Linea 107" is "107".
    var name: String {
        label.count > 6 && label.prefix(6).lowercased() == "linea " ? String(label.dropFirst(6)) : label
    }

    /// At most 6 characters: "FlixBus N436" is "N436", "Skibus Solda" is "Skibus". `nil` for a line that has only a
    /// long name, such as "Lido - Punta Sabbioni": its first letters would say nothing.
    var shortLabel: String? {
        let limit = 6
        if name.count <= limit { return name }
        if shortName == nil { return nil }
        let words = name.split(separator: " ")
        // A first word with a number is the name of another line: "12 barrato" is not "12".
        if let first = words.first, !first.contains(where: \.isNumber) {
            if let number = words.first(where: { $0.contains(where: \.isNumber) && $0.count <= limit }) { return String(number) }
            if (2...limit).contains(first.count) { return String(first) }
        }
        return name.prefix(limit - 1) + "…"
    }

    /// The type before the mode: for some operators a metro is a railway, for others a tram.
    var symbol: String {
        switch (routeType, mode) {
        case (1, _): "tram.fill.tunnel"
        case (5...7, _): "cablecar.fill"
        case (_, .rail): "train.side.front.car"
        case (_, .tram): "tram.fill"
        case (_, .ferry): "ferry.fill"
        default: "bus.fill"
        }
    }

    /// "Linea 4L", "Tram T1", "Treno RV".
    var spokenName: String {
        switch (routeType, mode) {
        case (1, _): String(localized: "Metro \(name)")
        case (5...7, _): String(localized: "Funivia \(name)")
        case (_, .rail): String(localized: "Treno \(name)")
        case (_, .tram): String(localized: "Tram \(name)")
        case (_, .ferry): String(localized: "Battello \(name)")
        default: String(localized: "Linea \(name)")
        }
    }
}
