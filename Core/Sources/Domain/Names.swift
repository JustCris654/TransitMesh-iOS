import Foundation

extension String {
    /// Whether the text of a search looks like an address, so that the addresses come before the stops: a kind of street
    /// at the start ("p.zza duomo"), a German street ("Museumstraße") or a house number after a name ("san marco 1234").
    /// Told by the text alone, before any answer. The web app follows the same rule.
    public var looksLikeAddress: Bool {
        let words = folded.words
        // "Goethestr." needs its full stop: without it, it could be "Mestre", still being typed.
        return startsWithKindOfStreet || words.contains(where: \.isGermanStreet) || folded.contains("str.")
            || zip(words, words.dropFirst()).contains { name, number in
                // Five digits are a postal code.
                1...4 ~= number.prefix(while: \.isNumber).count && name.count >= 3 && name.allSatisfy(\.isLetter)
                    && !numberedByOperators.contains(name)
            }
    }

    /// Whether the text of a search has the number of a house, so that a street among the answers is one whose number is
    /// not known. The one of "25 aprile", "roma via 20 settembre" or "p.zza 5 giornate" belongs to the name, the one of
    /// "via del corso 12" does not.
    public var hasHouseNumber: Bool {
        let words = folded.words
        let kindOfStreet = words.first == "v" ? 0 : words.firstIndex(where: kindsOfStreet.contains)
        return words.indices.dropFirst().contains { words[$0].first?.isNumber == true && $0 - 1 != kindOfStreet }
    }

    /// As a name on the map, not as a text that someone is typing.
    package var isNameOfStreet: Bool {
        startsWithKindOfStreet || folded.words.first?.isGermanStreet == true
    }

    /// Whether the text of a search says this name, to its end or further: "piazza armer", "piazza armerina enna".
    package func isNamed(in text: String) -> Bool {
        zip(folded.words, text.folded.words).allSatisfy { $0.hasPrefix($1) }
    }

    /// The words that tell whether two names are the same. The saints have one form, because the operators shorten them.
    /// `Rialto "A"` and `Burano (A)` are quays of one stop, and a long name can end as in "CIPRO (MA".
    package var nameWords: [String] {
        replacing(/\s*["(]\w{1,2}[")]?$/, with: "").folded.words
            .filter { !littleWords.contains($0) }.map { saints.contains($0) ? "s" : $0 }
    }

    private var folded: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// "p.zza" is one word.
    private var words: [String] {
        split { !$0.isLetter && !$0.isNumber && $0 != "." }.flatMap { part in
            let whole = part.filter { $0 != "." }
            return kindsOfStreet.contains(whole) ? [whole] : part.split(separator: ".").map(String.init)
        }
    }

    /// Something must follow: "via" alone can still become "Viareggio".
    private var startsWithKindOfStreet: Bool {
        let text = folded.drop(while: \.isWhitespace)
        let first = text.prefix { !$0.isWhitespace && $0 != "," }
        if first.hasPrefix("v.") { return text.count > 2 }
        return first.endIndex < text.endIndex && kindsOfStreet.contains(first.filter { $0 != "." })
    }

    private var isGermanStreet: Bool {
        hasSuffix("strasse") || ["gasse", "platz", "weg"].contains { hasSuffix($0) && count > $0.count }
    }
}

/// Without accents and full stops. "Borgo" and "vico" are left out: too many towns start with them.
private let kindsOfStreet: Set<String> = [
    "via", "viale", "vle", "vicolo", "vic", "piazza", "pza", "pzza", "piazzale", "ple", "pzle", "piazzetta", "ptta",
    "largo", "lgo", "corso", "cso", "strada", "str", "stradone", "salita", "contrada", "cda", "localita", "loc",
    "frazione", "fraz", "traversa", "circonvallazione", "lungomare", "lungolago", "lungotevere", "lungarno",
    "calle", "campo", "campiello", "fondamenta", "ramo", "salizada", "sottoportego",
]

/// The number after these is not the one of a house: "Linea 2", "Fermata 243 - Duomo".
private let numberedByOperators: Set<String> = [
    "linea", "linee", "linie", "bus", "autobus", "tram", "metro", "treno", "binario", "fermata", "terminal",
]

private let littleWords: Set<String> = ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "de"]
private let saints: Set<String> = ["san", "santo", "santa", "sant", "santi", "ss"]
