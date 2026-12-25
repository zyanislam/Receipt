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

        let amount = app.textFields["Amount"]
        tap(app.buttons["Add expense"].firstMatch, untilExists: amount)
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

    /// Two bills in a row, as fast as it goes. The second used to open with the first one's contents and replace it.
    @MainActor
    func testNextBillStartsEmpty() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["Start a hangout"].tap()
        let addField = app.textFields["Add someone new"]
        addField.tap()
        // Typed, but never added with the small button: Ana still comes along.
        addField.typeText("Ana")
        app.buttons["create"].tap()
        let amount = app.textFields["Amount"], title = app.textFields["What was it?"]
        for (value, name) in [("10", "First"), ("20", "Second")] {
            tap(app.buttons["Add expense"].firstMatch, untilExists: amount)
            XCTAssertNotEqual(amount.value as? String, "10", "a new bill starts empty")
            amount.tap()
            amount.typeText(value)
            title.tap()
            title.typeText(name)
            app.buttons["save"].tap()
        }
        for name in ["First", "Second"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.waitForExistence(timeout: 5))
        }
    }

    /// Add a friend with a photo from the library, and see them on People.
    @MainActor
    func testAddFriendWithPhoto() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        let addFriend = app.buttons["Add a friend"].firstMatch
        tap(app.tabBars.buttons["People"], untilExists: addFriend)
        let name = app.textFields["Name"]
        tap(addFriend, untilExists: name)
        name.tap()
        name.typeText("Ana")

        app.buttons["Add a photo"].tap()
        let picture = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 90), "the photo library opens") // slow the first time on a new simulator
        tap(picture, untilExists: app.buttons["Change photo"])

        app.buttons["addFriend"].tap()
        XCTAssertTrue(app.buttons["Ana"].waitForExistence(timeout: 15))
    }

    /// The empty home page can fill itself with a sample, which has a payment to confirm.
    @MainActor
    func testSampleFromEmptyHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["See a sample first"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Yes, it arrived'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5), "answering takes the card away")
    }

    /// Your share of the sample shows up in Spending, and leads back to it.
    @MainActor
    func testSpendingFromHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["See a sample first"].tap()
        let year = app.buttons["Year"]
        tap(app.buttons["Spending"], untilExists: year)
        year.tap()
        XCTAssertTrue(year.isSelected)
        let hangout = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sample dinner'")).firstMatch
        XCTAssertTrue(hangout.waitForExistence(timeout: 10))
        tap(hangout, untilExists: app.buttons["Settle up"])
    }

    /// Scan a photo from the library. It isn't a receipt, so the total has to be typed; it still becomes an expense.
    @MainActor
    func testScanFromPhotos() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["Start a hangout"].tap()
        let addField = app.textFields["Add someone new"]
        addField.tap()
        addField.typeText("Ana\n")
        app.buttons["create"].tap()

        let photos = app.buttons["Photos"]
        tap(app.buttons["Scan receipts"], untilExists: photos)
        photos.tap()
        let picture = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 90))
        let add = app.buttons["Add"]
        for _ in 0..<3 where !(add.exists && add.isEnabled) {
            picture.tap()
            _ = add.waitForExistence(timeout: 3)
        }
        add.tap()

        let total = app.textFields["Total"]
        XCTAssertTrue(total.waitForExistence(timeout: 60), "the photo was read")
        total.tap()
        total.typeText("90")
        let save = app.buttons["addReceipts"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons["Receipts (1)"].waitForExistence(timeout: 10), "it's kept with the hangout")
    }

    /// A tap made while a screen is still sliding in or loading can be lost. Like a person, tries again.
    @MainActor
    private func tap(_ element: XCUIElement, untilExists result: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<3 {
            if element.waitForExistence(timeout: 10), element.isHittable { element.tap() }
            if result.waitForExistence(timeout: 8) { return }
        }
        XCTFail("Tapping \(element) never showed \(result)", file: file, line: line)
    }
}
