import ActivityKit

/// What the card of the guidance says, on the lock screen and in the island. Words and not values: the app writes them all,
/// and the extension only draws them. Together at most 4 KB, beyond which iOS drops a change without an error.
nonisolated struct GuidanceAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Small, over the title: on board of what, or at which stop.
        var context: String?
        var title: String
        /// How far it is, or the name to look for.
        var figure: String?
        /// The time that belongs to it, which stays true when the card is seen late.
        var clock: String?
        var detail: String?
        /// Of SF Symbols.
        var symbol: String
        /// For the island. `nil`: only the symbol.
        var count: Count?
        /// All of it in sentences, for VoiceOver.
        var spoken = ""
    }

    struct Count: Codable, Hashable {
        /// "6", or "ora".
        var number: String
        /// "min" or "ferm.": a number alone could be either.
        var unit: String?
    }

    /// Once nobody has changed the card for a while: the app does not run any more.
    var stopped: ContentState
}
