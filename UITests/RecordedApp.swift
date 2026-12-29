import XCTest

extension XCUIAccessibilityAuditType {
    /// The names of streets and towns are texts that VoiceOver does not get, on purpose.
    static let overMap: Self = .elementDetection
    /// Also over the map. The audit fails the black texts of its bar, which are on the glass of the system.
    static let guidance: Self = [.overMap, .contrast]
}

/// What the flows share: the app with recorded answers, and the audit of a page.
@MainActor
extension XCTestCase {
    /// Without the two checks of large text: they report texts that do grow, as screenshots at the largest size show.
    ///
    /// `.overMap`: for a page that does not cover the map.
    func audit(_ app: XCUIApplication, without skipped: XCUIAccessibilityAuditType = []) throws {
        // Told together at the end: a failure in the middle of an audit leaves the run hanging.
        var issues: [String] = []
        try app.performAccessibilityAudit(for: .all.subtracting([.dynamicType, .textClipped, skipped])) { issue in
            let label = issue.element?.label ?? "?"
            // A text that the edge of the screen cuts is a pale one for the audit. What is there changes with the hour: a
            // journey after midnight has more lines.
            let isCut = issue.auditType == .contrast && issue.element.map { !app.frame.contains($0.frame) } == true
            // So is one under the bar at the bottom, which blurs what scrolls below it. Its own buttons are still checked.
            let isCovered =
                issue.auditType == .contrast
                && issue.element.map { text in
                    app.toolbars.allElementsBoundByIndex.contains { $0.frame.intersects(text.frame) }
                        && !app.toolbars.buttons.allElementsBoundByIndex.contains { $0.label.hasPrefix(label) }
                } == true
            // The link that Apple puts on its map.
            if label != "Avvisi legali", !isCut, !isCovered { issues.append("\(issue.compactDescription): \(label)") }
            return true
        }
        XCTAssertEqual(issues, [])
    }

    func launch(page: String? = nil, arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["recordedAnswers": Self.recordedAnswers]
        app.launchArguments = arguments
        app.resetAuthorizationStatus(for: .location)
        if let page { app.launchArguments += ["-openPage", page] }
        // A flow that stopped before can have left the phone on its side.
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        return app
    }

    private static let recordedAnswers: String = {
        let files = ["grpc", "json"].flatMap { kind in
            Bundle(for: StopAndTripTests.self).urls(forResourcesWithExtension: kind, subdirectory: nil) ?? []
        }
        let answers = files.map { ($0.deletingPathExtension().lastPathComponent, (try? Data(contentsOf: $0)) ?? Data()) }
        let json = try? JSONEncoder().encode(Dictionary(uniqueKeysWithValues: answers))
        return String(decoding: json ?? Data(), as: UTF8.self)
    }()
}
