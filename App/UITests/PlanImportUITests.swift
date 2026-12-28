import XCTest

@MainActor
final class PlanImportUITests: XCTestCase {
    func testCancellingThenOpeningTheSamePlanAsJSONAndSavingDismissesBothPreviews() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-ui-testing-plan-files", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()

        let preview = app.navigationBars["AI plan"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        preview.buttons["Cancel"].tap()
        // The second document has identical content. It must still be presented after cancellation.
        let confirm = preview.buttons["Import"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        let result = app.alerts["Plan imported"]
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.buttons["OK"].tap()
        XCTAssertTrue(app.tabBars.buttons["Plan"].waitForExistence(timeout: 10))
        XCTAssertFalse(preview.exists)
    }
}
