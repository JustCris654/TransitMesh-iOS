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

    /// At most 6 characters: "Linea 12" is "12", "Skibus Solda" is "Skibus". `nil` for a line that has only a
    /// long name, such as "Lido - Punta Sabbioni": its first letters would say nothing.
    var shortLabel: String? {
        let limit = 6
        var name = label
        if name.count > limit, name.lowercased().hasPrefix("linea ") { name = String(name.dropFirst(6)) }
        if name.count <= limit { return name }
        if shortName == nil { return nil }
        let word = name.prefix { $0 != " " }
        return (2...limit).contains(word.count) ? String(word) : name.prefix(limit - 1) + "…"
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
        case (1, _): String(localized: "Metro \(label)")
        case (5...7, _): String(localized: "Funivia \(label)")
        case (_, .rail): String(localized: "Treno \(label)")
        case (_, .tram): String(localized: "Tram \(label)")
        case (_, .ferry): String(localized: "Battello \(label)")
        default: String(localized: "Linea \(label)")
        }
    }
}
