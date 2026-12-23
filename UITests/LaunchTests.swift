import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testOpens() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["TransitMesh"].waitForExistence(timeout: 5))
    }
}
