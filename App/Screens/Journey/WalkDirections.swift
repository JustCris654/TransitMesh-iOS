import Domain
import Foundation

/// A step of a walk in words, that say only what the data knows: a way without a name stays without.
nonisolated struct WalkDirection: Hashable {
    var text: String
    /// Metres.
    var distance: Int
}

nonisolated extension Leg {
    private var steps: [WalkStep] { if case .walk(let steps) = kind { steps } else { [] } }

    /// Not a short walk to a platform, nor one where nothing has to be done.
    var needsDirections: Bool { distance >= 100 && steps.contains { $0.action != .depart && $0.action != .arrive } }

    var directions: [WalkDirection] {
        var directions: [WalkDirection] = []
        var (texts, distance) = ([String](), 0)
        for (index, step) in steps.enumerated() {
            // The stop is in the row after the steps: that the walk ends there is no news.
            if step.action == .arrive, step.side == nil, texts.isEmpty { continue }
            texts.append(step.parts.joined(separator: " "))
            distance += step.distance
            // Too short to look at the phone again before the next one. More than three nobody remembers.
            if step.distance < 20, index < steps.count - 1, texts.count < 3 { continue }
            let text = texts.joined(separator: String(localized: ", poi "))
            directions.append(WalkDirection(text: text.prefix(1).uppercased() + text.dropFirst(), distance: distance))
            (texts, distance) = ([], 0)
        }
        return directions
    }
}

nonisolated extension WalkStep {
    /// Of a sentence without a capital, because it can come after "poi".
    fileprivate var parts: [String] {
        let parts: [String?] =
            switch action {
            case .depart where way == .steps: [String(localized: "prendi le scale")]
            case .depart: [String(localized: "parti"), along]
            case .turn: [turn, along]
            case .carryOn: [String(localized: "prosegui"), slightSide ?? side, along]
            case .cross:
                [
                    String(localized: "attraversa"), side, crossedStreet ?? String(localized: "la strada"),
                    hasTrafficLights ? String(localized: "al semaforo") : nil,
                ] + (name == nil || name == crossedStreet ? [] : [String(localized: "e prosegui"), along])
            case .roundabout: [String(localized: "alla rotonda"), turn, along]
            case .stairs: [String(localized: "prendi le scale"), side, along]
            case .elevator: [String(localized: "prendi l'ascensore"), side]
            case .bridge: [String(localized: "passa il ponte pedonale"), side, along]
            case .underpass: [String(localized: "prendi il sottopasso"), side, along]
            case .arrive: [side.map { String(localized: "arrivi: è \($0)") } ?? String(localized: "arrivi")]
            }
        return parts.compactMap(\.self)
    }

    private var turn: String {
        switch direction {
        case .left, .right: [String(localized: "gira"), side].compactMap(\.self).joined(separator: " ")
        case .sharpLeft: String(localized: "gira quasi indietro a sinistra")
        case .sharpRight: String(localized: "gira quasi indietro a destra")
        case .slightLeft, .slightRight: [String(localized: "gira"), slightSide].compactMap(\.self).joined(separator: " ")
        case .straight: String(localized: "prosegui dritto")
        case nil: String(localized: "prosegui")
        }
    }

    /// `nil` for what is ahead, or nearly.
    fileprivate var side: String? {
        switch direction {
        case .left, .sharpLeft: String(localized: "a sinistra")
        case .right, .sharpRight: String(localized: "a destra")
        case .straight, .slightLeft, .slightRight, nil: nil
        }
    }

    private var slightSide: String? {
        switch direction {
        case .slightLeft: String(localized: "leggermente a sinistra")
        case .slightRight: String(localized: "leggermente a destra")
        default: nil
        }
    }

    /// Where the step goes. "lungo" when the name is that of the street next to the way.
    private var along: String? {
        guard let name else {
            return switch way {
            case .pedestrianStreet: String(localized: "nella via pedonale")
            case .square: String(localized: "nella piazza")
            case .cycleway: String(localized: "lungo la ciclabile")
            case .path: String(localized: "sul sentiero")
            // It can be a sidewalk, a crossing or the passage of a station.
            case .footway, .street, .steps, nil: nil
            }
        }
        if isNameOfStreetAlongside { return String(localized: "lungo \(name)") }
        let kind = name.prefix { !$0.isWhitespace }.lowercased()
        return ["ponte", "lungomare", "lungolago", "lungotevere", "lungarno", "viadotto", "sentiero"].contains(kind)
            ? String(localized: "sul \(name)") : String(localized: "in \(name)")
    }
}
