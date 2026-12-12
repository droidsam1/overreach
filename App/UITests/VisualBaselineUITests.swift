import XCTest

/// Capture real navigation with isolated synthetic repositories; attachments survive successful runs.
@MainActor
final class VisualBaselineUITests: XCTestCase {
    private var appearance = "light"
    private var textSize = "UICTContentSizeCategoryL"
    private var app = XCUIApplication()

    func testStandardBaseline() {
        captureBaseline(accessibilityText: false)
    }

    func testAccessibilityBaseline() {
        captureBaseline(accessibilityText: true)
    }

    private func captureBaseline(accessibilityText: Bool) {
        continueAfterFailure = false
        textSize = accessibilityText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        for mode in ["light", "dark"] {
            appearance = mode
            launch()
            capture("today-limited", ready: app.staticTexts["today.verdict"])
            tab("History")
            capture("history-empty", ready: app.staticTexts["No activities yet"])
            tab("Recovery")
            capture("recovery-empty", ready: app.staticTexts["No data yet"])

            launch(["-ui-testing-baseline", "-ui-testing-plan"])
            capture("today-recommendation", ready: app.staticTexts["today.verdict"])
            tab("History")
            capture("history-list", ready: button(startingWith: "Baseline strength"))
            tap(button(startingWith: "Baseline strength"))
            capture("history-detail", ready: app.navigationBars["Baseline strength"])
            app.navigationBars.buttons.firstMatch.tap()
            if accessibilityText {
                tap(button(startingWith: "Show as"))
                tap(app.buttons["Calendar"])
            } else {
                tap(app.segmentedControls.buttons["Calendar"])
            }
            tap(app.navigationBars.buttons["Today"])
            capture("history-day", ready: app.navigationBars["History"])

            launch(["-ui-testing-baseline"])
            tab("Train")
            capture("train-start", ready: app.buttons["Start empty session"])
            tap(app.buttons["Start empty session"])
            tap(app.buttons["Add exercise"])
            tap(app.buttons["Bench Press (Barbell)"])
            tap(app.buttons["Exercise options"].firstMatch)
            tap(app.buttons["Use last time's values"])
            let firstSets = app.buttons.matching(identifier: "Set 1 done")
            XCTAssertGreaterThan(firstSets.count, 0)
            let done = firstSets.element(boundBy: firstSets.count - 1)
            for _ in 0..<12 where !done.isHittable { app.swipeUp() }
            capture("train-live", ready: done)
            tap(done)
            capture("train-rest", ready: button(containing: "Skip rest"))
            tap(app.buttons["Finish"])
            if app.buttons["Save without counting them"].waitForExistence(timeout: 2) {
                tap(app.buttons["Save without counting them"])
            }
            capture("train-finish", ready: app.staticTexts["Workout saved to History"])
            tap(app.buttons["Done"])
            tab("Today")
            capture("today-completed", ready: app.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH %@", "completed")
            ).firstMatch)

            launch(["-ui-testing-baseline", "-ui-testing-plan"])

            tab("Plan")
            capture("plan-root", ready: app.buttons["Calendar"].firstMatch)
            tap(app.buttons["Calendar"].firstMatch)
            capture("plan-calendar", ready: app.navigationBars["Hybrid calendar"])
            tap(app.buttons["Add training day"])
            tap(app.buttons["Add strength day"])
            capture("plan-edit", ready: app.navigationBars["Strength day"])
            tap(app.buttons["Cancel"])

            launch(["-ui-testing-baseline", "-ui-testing-plan"])
            tab("Plan")
            tap(button(startingWith: "Ask AI"))
            capture("assistant", ready: app.buttons["Preview report"])
            tap(app.buttons["Preview report"])
            capture("assistant-preview", ready: app.navigationBars["Preview report"])

            launch(["-ui-testing-baseline", "-ui-testing-plan", "-ui-testing-ai-import"])
            tab("Plan")
            tap(button(startingWith: "Ask AI"))
            capture("assistant-import", ready: app.navigationBars["AI plan"])

            launch(["-ui-testing-baseline"])
            tab("Recovery")
            let recovery = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Recovery"))
                .firstMatch
            capture("recovery-root", ready: recovery)
            tap(recovery)
            capture("recovery-reading", ready: app.buttons["Source and coverage"].firstMatch)
            tap(app.buttons["Source and coverage"].firstMatch)
            capture("recovery-source", ready: app.buttons["Source and coverage"].firstMatch)
            // Charts are below the reading cards. Keep this labeled separately from the top-of-screen capture.
            let trends = app.staticTexts["Trends"]
            for _ in 0..<20 where !trends.isHittable { app.swipeUp() }
            capture("recovery-chart", ready: trends)

            launch()
            tap(app.buttons["Settings"])
            capture("settings", ready: app.navigationBars["Settings"])
            tap(app.buttons["Exercises"])
            capture("exercises", ready: app.navigationBars["Exercises"])
            app.navigationBars.buttons.firstMatch.tap()
            tap(button(containing: "Garmin"))
            capture("garmin-welcome", ready: app.buttons["Get started"])
            tap(app.buttons["Get started"])
            capture("garmin-create-key", ready: app.descendants(matching: .any)["Step 1"])

            launch(["-ui-testing-onboarding"])
            capture("onboarding", ready: app.buttons["Skip setup"])
            launch(["-ui-testing-baseline", "-ui-testing-whats-new"])
            capture("whats-new", ready: app.buttons["Continue"])

            launch(["-ui-testing-baseline", "-ui-testing-source-failure"])
            tab("Recovery")
            capture("recovery-retry", ready: app.buttons["Try again"])
            launch(["-ui-testing-baseline", "-ui-testing-source-loading"])
            tab("Recovery")
            capture("recovery-loading", ready: app.navigationBars["Recovery & Progress"])
            app.terminate()
        }
    }

    private func launch(_ fixture: [String] = []) {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-history.layout", "list",
            "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", textSize,
        ] + fixture
        app.launch()
    }

    private func tab(_ name: String) { tap(app.tabBars.buttons[name]) }

    private func button(startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", text)).firstMatch
    }

    private func tap(_ element: XCUIElement) {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<12 where !element.exists || !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.exists, app.debugDescription)
        XCTAssertTrue(element.isHittable, element.debugDescription)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 15), .completed)
        element.tap()
    }

    private func capture(_ state: String, ready element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 20), "Missing state: \(state). \(app.debugDescription)")
        let label = "\(state)--\(appearance)--\(textSize)"
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = label
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let metadata = XCTAttachment(string: """
        state=\(state)
        appearance=\(appearance)
        textSize=\(textSize)
        locale=en_US
        languages=en
        fixtureArguments=\(app.launchArguments.joined(separator: " "))
        capturedAt=\(Date().ISO8601Format())
        viewport=\(app.frame)
        """)
        metadata.name = label + "--metadata"
        metadata.lifetime = .keepAlways
        add(metadata)
    }
}
