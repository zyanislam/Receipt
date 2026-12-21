import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunchesToHangouts() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["Hangouts"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["People"].exists)
    }
}
