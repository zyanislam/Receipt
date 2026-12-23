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

    /// Add a friend with a photo from the library, and see them on People.
    @MainActor
    func testAddFriendWithPhoto() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.tabBars.buttons["People"].tap()
        app.buttons["Add a friend"].firstMatch.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Ana")

        app.buttons["Add a photo"].tap()
        let picture = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 20), "the photo library opens")
        picture.tap()
        XCTAssertTrue(app.buttons["Change photo"].waitForExistence(timeout: 20), "the photo is on the circle")

        app.buttons["addFriend"].tap()
        XCTAssertTrue(app.buttons["Ana"].waitForExistence(timeout: 5))
    }
}
