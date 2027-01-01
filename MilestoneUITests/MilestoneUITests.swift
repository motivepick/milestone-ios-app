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
        let newTask = app.textFields["newTask"]
        XCTAssertTrue(newTask.waitForExistence(timeout: 15))

        let name = "Buy milk \(Int.random(in: 1000...9999))"
        newTask.tap()
        newTask.typeText(name + "\n")
        let row = app.cells.containing(.staticText, identifier: name).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))

        row.staticTexts[name].tap()
        app.buttons["Tomorrow"].tap()
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(row.staticTexts["Tomorrow"].waitForExistence(timeout: 5))

        row.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Task completed"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[name].exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))

        // The changes reached the back end
        app.terminate()
        app.launchArguments.removeAll { $0 == "-resetLogin" }
        app.launch()
        app.swipeDown()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10))

        app.buttons["menu"].tap()
        app.buttons["Delete tasks and log out"].tap()
        XCTAssertTrue(app.buttons["tryWithoutLogin"].waitForExistence(timeout: 10))
    }
}
