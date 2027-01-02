import XCTest

/// Runs against the production back end unless `TEST_RUNNER_MILESTONE_API_URL` points elsewhere.
/// The temporary user is deleted at the end together with their tasks.
final class MilestoneUITests: XCTestCase {
    @MainActor
    func testGroomingTheTasks() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-resetLogin", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let url = ProcessInfo.processInfo.environment["MILESTONE_API_URL"] {
            app.launchEnvironment["MILESTONE_API_URL"] = url
        }
        app.launch()

        app.buttons["tryWithoutLogin"].tap()
        let newTask = app.textViews["newTask"]
        XCTAssertTrue(newTask.waitForExistence(timeout: 15))
        // A new task is typed in line with the names of the tasks
        let firstTask = app.buttons.matching(identifier: "openTask").firstMatch
        XCTAssertTrue(firstTask.waitForExistence(timeout: 5))
        XCTAssertEqual(newTask.frame.minX, firstTask.frame.minX, accuracy: 1)

        let name = "Buy milk \(Int.random(in: 1000...9999))"
        newTask.tap()
        // A long thought wraps and can be read before it is added, then the field is one line again
        let oneLine = newTask.frame.height
        newTask.typeText("Call the bank and ask why the card does not work abroad, and about the cashback on travel")
        XCTAssertGreaterThan(newTask.frame.height, oneLine * 2)
        newTask.typeText("\n")
        XCTAssertEqual(newTask.frame.height, oneLine, accuracy: 1)
        newTask.typeText(name + "\n")
        let task = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5))

        // The keyboard stays for the next task, Return on the empty field or a tap outside of it hides the keyboard
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        newTask.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        newTask.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " tasks")).firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.navigationBars.buttons["Done"].exists)
        newTask.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))

        task.tap()
        app.buttons["Tomorrow"].tap()
        // The calendar opens only on demand, so Delete stays in sight
        XCTAssertFalse(app.datePickers.firstMatch.exists)
        XCTAssertTrue(app.buttons["Delete"].isHittable)
        app.buttons["Pick a date"].tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 3))
        app.buttons["Pick a date"].tap()
        XCTAssertTrue(app.datePickers.firstMatch.waitForNonExistence(timeout: 3))
        let note = app.textFields["taskDescription"]
        note.tap()
        note.typeText("2 liters")
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["\(name), Tomorrow, 2 liters"].waitForExistence(timeout: 5))

        // Long press and drag the new task from the top to the bottom of the demo tasks
        let first = app.buttons.matching(identifier: "openTask").element(boundBy: 0)
        let last = app.buttons.matching(identifier: "openTask").element(boundBy: 2)
        XCTAssertEqual(first.label, task.label)
        first.press(forDuration: 1, thenDragTo: last, withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertEqual(app.buttons.matching(identifier: "openTask").element(boundBy: 2).label, task.label)

        let row = app.cells.containing(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        row.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Task completed"].waitForExistence(timeout: 5))
        XCTAssertFalse(task.exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(task.waitForExistence(timeout: 5))

        // The changes reached the back end
        app.terminate()
        app.launchArguments.removeAll { $0 == "-resetLogin" }
        app.launch()
        app.swipeDown()
        XCTAssertTrue(task.waitForExistence(timeout: 10))

        // A task put off for later leaves the tasks until it is brought back
        task.tap()
        app.buttons["Put off for later"].tap()
        XCTAssertTrue(app.staticTexts["Moved to later"].waitForExistence(timeout: 5))
        XCTAssertTrue(task.waitForNonExistence(timeout: 3))
        app.buttons["menu"].tap()
        app.buttons["Later"].tap()
        XCTAssertTrue(task.waitForExistence(timeout: 10))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.lifetime = .keepAlways
        add(screenshot)
        task.swipeLeft()
        app.buttons["To tasks"].tap()
        XCTAssertTrue(task.waitForNonExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(task.waitForExistence(timeout: 5))

        // The closed tasks are grouped by the day the back end closed them
        app.cells.containing(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.buttons["Done"].tap()
        app.buttons["menu"].tap()
        app.buttons["Closed"].tap()
        app.swipeDown()
        XCTAssertTrue(task.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Today"].exists)
        app.navigationBars.buttons.firstMatch.tap()

        // The search finds the closed task by a word of its note, and it can be reopened right there
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("LITERS")
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Closed · 1"].exists)
        app.cells.containing(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.buttons["Reopen"].tap()
        XCTAssertTrue(app.staticTexts["Tasks · 1"].waitForExistence(timeout: 3))
        search.tap()
        search.typeText(" nothing like this")
        XCTAssertTrue(task.waitForNonExistence(timeout: 3))
        app.buttons["close"].tap()
        XCTAssertTrue(task.waitForExistence(timeout: 3))

        app.buttons["menu"].tap()
        app.buttons["Delete tasks and log out"].tap()
        XCTAssertTrue(app.buttons["tryWithoutLogin"].waitForExistence(timeout: 10))
    }
}
