import XCTest

@MainActor
final class PlanAuditUITests: XCTestCase {
    func testFindingShowsEvidenceAndCanBeDismissedAtLargestTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-ui-testing-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()

        let plan = app.tabBars.buttons["Plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 10))
        plan.tap()
        XCTAssertTrue(app.navigationBars["Plan"].waitForExistence(timeout: 10), "The Plan tab opens")
        let block = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Current block")).firstMatch
        for _ in 0..<6 where !block.isHittable { app.swipeUp() }
        XCTAssertTrue(block.isHittable)
        block.tap()

        let finding = "No upper-body strength sets."
        let dismiss = app.buttons["Dismiss finding: \(finding)"]
        for _ in 0..<12 where !dismiss.isHittable { app.swipeUp() }
        XCTAssertTrue(dismiss.isHittable)
        XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", finding, "Evidence: coaching heuristic"
        )).firstMatch.exists)

        dismiss.tap()
        XCTAssertFalse(dismiss.exists)
    }

    func testNextSessionLeadsOverPendingPlanningPromptsAtLargestTextSize() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-ui-testing-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()

        let plan = app.tabBars.buttons["Plan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 10))
        plan.tap()
        XCTAssertTrue(app.navigationBars["Plan"].waitForExistence(timeout: 10))

        let next = app.staticTexts["Next dated session"]
        let planning = app.staticTexts["Planning"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(planning.exists)
        XCTAssertLessThan(next.frame.minY, planning.frame.minY)
        XCTAssertTrue(app.buttons["Calendar"].exists)
        XCTAssertFalse(app.buttons["Hybrid calendar"].exists)
    }
}
