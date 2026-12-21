import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunchesToHangouts() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Hangouts"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["People"].exists)
    }

    /// The basic loop: new hangout → expense → check everyone off.
    @MainActor
    func testEqualSplitAndCheckOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.buttons["New hangout"].firstMatch.tap()
        let addField = app.textFields["Add someone new"]
        addField.tap()
        addField.typeText("Ana\n")
        addField.typeText("Rafi\n")
        app.buttons["Create"].tap()

        app.buttons["Add expense"].firstMatch.tap()
        app.textFields["Amount"].typeText("90")
        app.buttons["Save"].tap()

        XCTAssertTrue(app.staticTexts["You paid · split 3 ways"].waitForExistence(timeout: 5))
        app.buttons["Settle up · 2 to pay"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pays you'")).firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pays you'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Everyone's square"].waitForExistence(timeout: 5))
    }
}
