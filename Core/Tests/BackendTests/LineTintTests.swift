import Domain
import Testing

/// The first rows of the table "Contrast" in `docs/design.md`, over the colours that a feed can have.
@Test func everyLineCanBeReadOnItsTint() throws {
    func color(_ hex: String) throws -> LineColor { try #require(LineColor(hex: hex)) }
    let (accent, darkAccent) = (try color("#0D5A60"), try color("#86D2CF"))
    let (quiet, darkQuiet) = (try color("#666669"), try color("#AEAEB2"))
    let (behind, darkBehind) = (try color("#7F7F84"), try color("#828287"))
    let (card, darkCard) = (LineColor.white, try color("#262C2D"))

    // The lowest contrast of each pair, and what the table promises.
    var lowest: [String: (found: Double, promised: Double)] = [:]
    func check(_ pair: String, _ one: LineColor, on other: LineColor, _ promised: Double) {
        lowest[pair] = (min(lowest[pair]?.found ?? .infinity, one.contrast(with: other)), promised)
    }
    let channel = stride(from: UInt8(0), through: 255, by: 5)
    for red in channel {
        for green in channel {
            for blue in channel {
                let feed = LineColor(red: red, green: green, blue: blue)
                let tint = LineTint(feed)
                check("text on a row", tint.light.text, on: tint.light.row, 9.3)
                check("text on a row, dark", tint.dark.text, on: tint.dark.row, 10.6)
                check("accent on a page", accent, on: tint.light.page, 7.0)
                check("accent on a page, dark", darkAccent, on: tint.dark.page, 10.0)
                check("quiet on a page", quiet, on: tint.light.page, 5.0)
                check("quiet on a page, dark", darkQuiet, on: tint.dark.page, 7.8)
                check("rail on a row", tint.light.rail, on: tint.light.row, 3.1)
                check("rail on a row, dark", tint.dark.rail, on: tint.dark.row, 4.2)
                check("rail on a card", tint.light.rail, on: card, 3.8)
                check("rail on a card, dark", tint.dark.rail, on: darkCard, 4.5)
                check("rail behind the vehicle on a row", behind, on: tint.light.row, 3.1)
                check("rail behind the vehicle on a row, dark", darkBehind, on: tint.dark.row, 3.2)
                check("text on a badge", feed.readableText(nil), on: feed, 4.5)
            }
        }
    }
    for (pair, contrast) in lowest {
        #expect(contrast.found >= contrast.promised, "\(pair): \(contrast.found)")
    }

    // A line without a colour of its own looks like any other one without: warm, and never white.
    let grey = LineTint(.white)
    #expect(grey.light.row == LineTint(.black).light.row)
    #expect(try grey.light.row == color("#ECE8E4"))
}
