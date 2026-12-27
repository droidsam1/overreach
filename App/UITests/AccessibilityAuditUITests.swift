import XCTest

/// Manual device checks use the same synthetic stores and launch settings as VisualBaselineUITests.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private struct Exception {
        let screen: String
        let identifier: String
        let type: XCUIAccessibilityAuditType
        let issueNumber: Int
    }

    // One entry per verified violation. Link the tracking issue beside each entry.
    private static let exceptions: [Exception] = []
    private var app = XCUIApplication()
    private var configuration = ""

    func testToday() {
        exercise(["-ui-testing-baseline", "-ui-testing-plan"]) {
            try audit("today", ready: app.staticTexts["today.verdict"])
        }
    }

    func testActiveSet() {
        exercise(["-ui-testing-baseline"]) {
            try tap(app.tabBars.buttons["Train"])
            try tap(app.buttons["Start empty session"])
            try tap(app.buttons["Add exercise"])
            try tap(app.buttons["Bench Press (Barbell)"])
            try audit("train-active", ready: app.switches["workout.set.done.working.1"])
        }
    }

    func testHistory() {
        exercise(["-ui-testing-baseline"]) {
            try tap(app.tabBars.buttons["History"])
            try audit("history", ready: button(prefix: "Baseline strength"))
        }
    }

    func testPlanFindings() {
        exercise(["-ui-testing-plan"]) {
            try tap(app.tabBars.buttons["Plan"])
            try audit("plan", ready: app.buttons["Calendar"].firstMatch)
            try tap(button(prefix: "Current block"))
            try audit("plan-findings", ready: app.buttons["Dismiss finding: No upper-body strength sets."])
        }
    }

    func testRunningIntensity() {
        exercise(["-ui-testing-plan"]) {
            try tap(app.tabBars.buttons["Plan"])
            try tap(button(prefix: "Goal"))
            try tap(button(prefix: "Running goal"))
            try tap(app.buttons["Running goal progress"])
            try audit("running-intensity", ready: app.staticTexts["Training intensity"])
        }
    }

    func testRecoveryTrends() {
        exercise(["-ui-testing-baseline"]) {
            try tap(app.tabBars.buttons["Recovery"])
            let recovery = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Recovery"))
            try audit("recovery", ready: recovery.firstMatch)
            try tap(recovery.firstMatch)
            try audit("trends", ready: app.staticTexts["Trends"], swipes: 40)
        }
    }

    func testSettingsAndGarmin() {
        exercise([]) {
            try tap(app.buttons["Settings"])
            try audit("settings", ready: app.navigationBars["Settings"])
            try tap(app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", "Garmin")).firstMatch)
            try audit("garmin-welcome", ready: app.buttons["Get started"])
            try tap(app.buttons["Get started"])
            try audit("garmin-setup", ready: app.descendants(matching: .any)["Step 1"])
        }
    }

    private func exercise(_ fixture: [String], steps: () throws -> Void) {
        continueAfterFailure = true
        for appearance in ["light", "dark"] {
            for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
                configuration = "\(appearance)--\(size)"
                app = XCUIApplication()
                app.launchArguments = [
                    "-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                    "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", size,
                ] + fixture
                app.launch()
                do {
                    try steps()
                } catch {
                    XCTFail("Incomplete audit for \(configuration): \(error)")
                }
                app.terminate()
            }
        }
    }

    private func button(prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func tap(_ element: XCUIElement) throws {
        try reveal(element, swipes: 12)
        element.tap()
    }

    private struct MissingElement: Error {
        let description: String
    }

    private func reveal(_ element: XCUIElement, swipes: Int) throws {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<swipes where !element.exists || !element.isHittable { app.swipeUp() }
        for _ in 0..<swipes where !element.exists || !element.isHittable { app.swipeDown() }
        guard element.exists, element.isHittable else { throw MissingElement(description: element.description) }
    }

    private func audit(_ screen: String, ready element: XCUIElement, swipes: Int = 12) throws {
        try reveal(element, swipes: swipes)
        let capture = XCTAttachment(screenshot: app.screenshot())
        capture.name = "\(screen)--\(configuration)"
        capture.lifetime = .keepAlways
        add(capture)
        try app.performAccessibilityAudit { issue in
            guard let identifier = issue.element?.identifier, !identifier.isEmpty else { return false }
            return Self.exceptions.contains {
                $0.issueNumber > 0 && $0.screen == screen && $0.identifier == identifier && $0.type == issue.auditType
            }
        }
    }
}
