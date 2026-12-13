import XCTest

/// Capture real navigation with isolated synthetic repositories; attachments survive successful runs.
@MainActor
final class VisualBaselineUITests: XCTestCase {
    private var appearance = "light"
    private var textSize = "UICTContentSizeCategoryL"
    private var app = XCUIApplication()

    func testStandardBaseline() { captureBaseline(accessibilityText: false) }
    func testAccessibilityBaseline() { captureBaseline(accessibilityText: true) }
    func testTrainStandardBaseline() { captureTrainingBaseline(accessibilityText: false) }
    func testTrainAccessibilityBaseline() { captureTrainingBaseline(accessibilityText: true) }
    func testAccessibilityDetailsBaseline() {
        continueAfterFailure = true
        textSize = "UICTContentSizeCategoryAccessibilityXXXL"
        for mode in ["light", "dark"] {
            appearance = mode
            flow("Recovery") { try captureRecovery(accessibilityText: true) }
            flow("Garmin") { try captureGarmin(accessibilityText: true) }
        }
        app.terminate()
    }

    private func captureBaseline(accessibilityText: Bool) {
        continueAfterFailure = true
        textSize = accessibilityText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        for mode in ["light", "dark"] {
            appearance = mode
            flow("empty states") {
                launch()
                try capture("today-limited", ready: app.staticTexts["today.verdict"])
                try tab("History")
                try capture("history-empty", ready: app.staticTexts["No activities yet"])
                try tab("Recovery")
                try capture("recovery-empty", ready: app.staticTexts["No data yet"])
            }
            flow("populated Today") {
                launch(["-ui-testing-baseline", "-ui-testing-plan"])
                try capture("today-recommendation", ready: app.staticTexts["today.verdict"])
            }
            flow("History") {
                launch(["-ui-testing-baseline"])
                try tab("History")
                try capture("history-list", ready: button(startingWith: "Baseline strength"))
                try tap(button(startingWith: "Baseline strength"))
                try capture("history-detail", ready: app.navigationBars["Baseline strength"])
                try tap(app.navigationBars.buttons.firstMatch)
                if accessibilityText {
                    try tap(button(startingWith: "Show as"))
                    try tap(app.buttons["Calendar"])
                } else {
                    try tap(app.segmentedControls.buttons["Calendar"])
                }
                try tap(app.navigationBars.buttons["Today"])
                try capture("history-day", ready: app.navigationBars["History"])
            }
            flow("Train") {
                try captureTrain()
            }
            flow("Plan") {
                launch(["-ui-testing-baseline", "-ui-testing-plan"])
                try tab("Plan")
                try capture("plan-root", ready: app.buttons["Calendar"].firstMatch)
                try tap(app.buttons["Calendar"].firstMatch)
                try capture("plan-calendar", ready: app.navigationBars["Hybrid calendar"])
                try tap(app.buttons["Add training day"])
                try tap(app.buttons["Add strength day"])
                try capture("plan-edit", ready: app.navigationBars["Strength day"])
            }
            flow("Assistant preview") {
                launch(["-ui-testing-baseline", "-ui-testing-plan"])
                try tab("Plan")
                try tap(button(startingWith: "Ask AI"))
                try capture("assistant", ready: app.navigationBars["Ask AI"])
                try tap(app.buttons["Preview report"])
                try capture("assistant-preview", ready: app.navigationBars["Preview report"])
            }
            flow("Assistant import") {
                launch(["-ui-testing-baseline", "-ui-testing-plan", "-ui-testing-ai-import"])
                try tab("Plan")
                try tap(button(startingWith: "Ask AI"))
                try capture("assistant-import", ready: app.navigationBars["AI plan"])
            }
            flow("Recovery") {
                try captureRecovery(accessibilityText: accessibilityText)
            }
            flow("Settings and Exercises") {
                launch()
                try tap(app.buttons["Settings"])
                try capture("settings", ready: app.navigationBars["Settings"])
                try tap(app.buttons["Exercises"])
                try capture("exercises", ready: app.navigationBars["Exercises"])
            }
            flow("Garmin") {
                try captureGarmin(accessibilityText: accessibilityText)
            }
            flow("Onboarding") {
                launch(["-ui-testing-onboarding"])
                try capture("onboarding", ready: app.buttons["Skip setup"])
            }
            flow("What's new") {
                launch(["-ui-testing-baseline", "-ui-testing-whats-new"])
                try capture("whats-new", ready: app.buttons["Continue"])
            }
            flow("Recovery retry") {
                launch(["-ui-testing-baseline", "-ui-testing-source-failure"])
                try tab("Recovery")
                try capture("recovery-retry", ready: app.buttons["Try again"])
            }
            flow("Recovery loading") {
                launch(["-ui-testing-baseline", "-ui-testing-source-loading"])
                try tab("Recovery")
                let loading = app.descendants(matching: .any)["Loading recovery…"]
                try capture("recovery-loading", ready: loading)
            }
            app.terminate()
        }
    }

    private func captureRecovery(accessibilityText: Bool) throws {
        launch(["-ui-testing-baseline"])
        try tab("Recovery")
        let recovery = app.scrollViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Recovery")
        ).firstMatch
        try capture("recovery-root", ready: recovery)
        try tap(recovery)
        let coverage = app.buttons["Source and coverage"].firstMatch
        try capture("recovery-reading", ready: coverage)
        try tap(coverage)
        let origin = app.staticTexts["From Garmin"]
        try frameReading(origin)
        try capture("recovery-source", ready: origin)
        let trends = app.staticTexts["Trends"]
        try reveal(trends, swipes: 40)
        if accessibilityText { app.swipeUp() }
        try capture("recovery-chart", ready: trends)
    }

    private func captureGarmin(accessibilityText: Bool) throws {
        launch()
        try tap(app.buttons["Settings"])
        try tap(button(containing: "Garmin"))
        try capture("garmin-welcome", ready: app.buttons["Get started"])
        try tap(app.buttons["Get started"])
        let firstStep = app.descendants(matching: .any)["Step 1"]
        try capture("garmin-create-key", ready: firstStep)
        if accessibilityText {
            try frameReading(firstStep, topFraction: 0.32)
            try capture("garmin-key-instructions", ready: firstStep)
        }
    }

    private func captureTrainingBaseline(accessibilityText: Bool) {
        continueAfterFailure = true
        textSize = accessibilityText ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        for mode in ["light", "dark"] {
            appearance = mode
            flow("Train") { try captureTrain() }
        }
        app.terminate()
    }

    private func captureTrain() throws {
        launch(["-ui-testing-baseline"])
        try tab("Train")
        try capture("train-start", ready: app.buttons["Start empty session"])
        try tap(app.buttons["Start empty session"])
        try tap(app.buttons["Add exercise"])
        try tap(app.buttons["Bench Press (Barbell)"])
        let done = app.switches["workout.set.done.working.1"]
        try reveal(done)
        try capture("train-live", ready: done)
        try tap(done)
        try capture("train-rest", ready: button(containing: "Skip rest"))
        try tap(app.buttons["Finish"])
        if app.buttons["Save without counting them"].waitForExistence(timeout: 2) {
            try tap(app.buttons["Save without counting them"])
        }
        try capture("train-finish", ready: app.staticTexts["Workout saved to History"])
        try tap(app.buttons["Done"])
        try tab("Today")
        try capture("today-completed", ready: app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@", "completed")
        ).firstMatch)
    }

    private struct MissingState: Error { let name: String }

    private func flow(_ name: String, steps: () throws -> Void) {
        do {
            try steps()
        } catch {
            let details = XCTAttachment(string: "\(error)\n\(app.debugDescription)")
            details.name = "missing--\(name)--\(appearance)--\(textSize)"
            details.lifetime = .keepAlways
            add(details)
            XCTFail("Incomplete capture flow: \(name), \(appearance), \(textSize): \(error)")
            app.terminate()
        }
    }

    private func launch(_ fixture: [String] = []) {
        app.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", textSize,
        ] + fixture
        app.launch()
    }

    private func tab(_ name: String) throws { try tap(app.tabBars.buttons[name]) }

    private func button(startingWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", text)).firstMatch
    }

    private func reveal(_ element: XCUIElement, swipes: Int = 12) throws {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<swipes where !element.exists || !element.isHittable { app.swipeUp() }
        for _ in 0..<swipes where !element.exists || !element.isHittable { app.swipeDown() }
        guard element.exists, element.isHittable else { throw MissingState(name: element.description) }
    }

    /// Text can have a hit point while its useful content is below the viewport. Anchor it without a fling.
    private func frameReading(_ element: XCUIElement, topFraction: CGFloat = 0.15) throws {
        guard element.waitForExistence(timeout: 10) else { throw MissingState(name: element.description) }
        let target = app.frame.height * 0.35
        let visibleTop = app.frame.height * topFraction
        let limit = app.frame.height * 0.15
        for _ in 0..<12 {
            let distance = element.frame.minY - target
            if element.frame.minY >= visibleTop, distance <= 24 { return }
            let offset = max(-limit, min(limit, distance))
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(
                forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -offset)),
                withVelocity: .slow, thenHoldForDuration: 0.15
            )
        }
        throw MissingState(name: "Could not frame \(element.description): \(element.frame)")
    }

    private func tap(_ element: XCUIElement) throws {
        try reveal(element)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: element)
        guard XCTWaiter.wait(for: [enabled], timeout: 15) == .completed else {
            throw MissingState(name: "Disabled: \(element.description)")
        }
        element.tap()
    }

    private func capture(_ state: String, ready element: XCUIElement) throws {
        guard element.waitForExistence(timeout: 20) else { throw MissingState(name: state) }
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
        timeZone=\(TimeZone.current.identifier)
        fixtureArguments=\(app.launchArguments.joined(separator: " "))
        capturedAt=\(Date().ISO8601Format())
        viewport=\(app.frame)
        readyFrame=\(element.frame)
        """)
        metadata.name = label + "--metadata"
        metadata.lifetime = .keepAlways
        add(metadata)
    }
}
