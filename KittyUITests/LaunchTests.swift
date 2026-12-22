import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunchesToHangouts() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["Start a hangout"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["People"].exists)
    }

    /// The basic loop: new hangout → expense → check everyone off.
    @MainActor
    func testEqualSplitAndCheckOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        app.buttons["Start a hangout"].tap()
        let addField = app.textFields["Add someone new"]
        addField.tap()
        addField.typeText("Ana\n")
        addField.typeText("Rafi\n")
        app.buttons["create"].tap()

        app.buttons["Add expense"].firstMatch.tap()
        let amount = app.textFields["Amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 10))
        amount.tap()
        amount.typeText("90")
        app.buttons["save"].tap()

        app.buttons["Settle up"].tap()
        let markPaid = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark paid'"))
        XCTAssertTrue(markPaid.firstMatch.waitForExistence(timeout: 5))

        // Marking paid can be undone.
        markPaid.firstMatch.tap()
        app.buttons["Undo"].tap()
        XCTAssertEqual(markPaid.count, 2)

        markPaid.firstMatch.tap()
        markPaid.firstMatch.tap()
        let square = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nobody owes anything'")).firstMatch
        XCTAssertTrue(square.waitForExistence(timeout: 5))
    }
}
