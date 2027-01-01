import XCTest

/// The cycle calendar, history and phase texts (#1121, #1158, #1108) at the default and the largest text size:
/// what VoiceOver reads is asserted, and each screen is captured. Audit findings are attached for review and do not
/// fail the test (ADR-0080); on-device VoiceOver order and gestures are out of reach here.
@MainActor
final class CycleAccessibilityUITests: XCTestCase {
    func testCycleScreensAtDefaultTextSize() {
        walk(name: "default", category: "UICTContentSizeCategoryL")
    }

    func testCycleScreensAtAccessibilityTextSize() {
        walk(name: "accessibility", category: "UICTContentSizeCategoryAccessibilityXXXL")
    }

    private func walk(name: String, category: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-testing", "-ui-testing-baseline", "-ui-testing-cycle", "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US", "-UIPreferredContentSizeCategoryName", category,
        ]
        app.launch()

        let recovery = app.tabBars.buttons["Recovery"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 10), app.debugDescription)
        recovery.tap()
        open("recovery.cycle", in: app)
        capture(app, "cycle-\(name)")
        walkLogSheet(app, name)

        walkThisPhase(app, name)

        open("cycle.calendar", in: app)
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 10), app.debugDescription)
        let previousMonth = app.buttons["Previous month"]
        reveal(previousMonth, in: app)
        XCTAssertTrue(app.buttons["Next month"].exists, "Month buttons need spoken names")
        // Grid cell or list row: a day up to today is a button that reads its date and state.
        let today = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10), "Today must be spoken\n\(app.debugDescription)")
        audit(app, "calendar-\(name)")
        scroll(app, capturing: "calendar-\(name)")
        previousMonth.tapAfterScrollingUp(in: app)
        XCTAssertTrue(today.waitForNonExistence(timeout: 10), "Previous month must replace the current one")
        let period = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Logged period")).firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 10), "Period days must be spoken\n\(app.debugDescription)")
        capture(app, "calendar-\(name)-previous")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        open("cycle.history", in: app)
        XCTAssertTrue(app.navigationBars["Cycle history"].waitForExistence(timeout: 10), app.debugDescription)
        let chart = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Lengths of 12 cycles")
        ).firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 10), "The bars need a spoken summary\n\(app.debugDescription)")
        audit(app, "history-\(name)")
        scroll(app, capturing: "history-\(name)")

        let previousCycles = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Previous cycles")
        ).firstMatch
        for _ in 0..<12 where !previousCycles.isHittable { app.swipeDown() }
        reveal(previousCycles, in: app)
        previousCycles.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "days, period of")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "A cycle row reads as one button\n\(app.debugDescription)")
        audit(app, "previous-cycles-\(name)")
        scroll(app, capturing: "previous-cycles-\(name)")
    }

    /// The fixture's left-out cycle hides the estimate, so no phase is selected until one is picked.
    private func walkThisPhase(_ app: XCUIApplication, _ name: String) {
        open("cycle.phase", in: app)
        XCTAssertTrue(app.navigationBars["This phase"].waitForExistence(timeout: 10), app.debugDescription)
        let elements = app.descendants(matching: .any)
        let outcome = elements.matching(NSPredicate(format: "label CONTAINS %@", "Average differences between phases"))
        XCTAssertTrue(outcome.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let picker = app.buttons["cycle.phase.picker"]
        reveal(picker, in: app)
        picker.tap()
        app.buttons["Before ovulation"].tap()
        let description = elements.matching(NSPredicate(format: "label CONTAINS %@", "On average, strength"))
        XCTAssertTrue(description.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        audit(app, "phase-\(name)")
        scroll(app, capturing: "phase-\(name)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Today's log with every group open.
    private func walkLogSheet(_ app: XCUIApplication, _ name: String) {
        let logToday = app.buttons["Log today"]
        reveal(logToday, in: app)
        logToday.tap()
        XCTAssertTrue(app.navigationBars["Cycle log"].waitForExistence(timeout: 10), app.debugDescription)
        for title in ["LH test", "Heavy bleeding signs and pain", "Notes"] {
            let group = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
            reveal(group, in: app)
            group.tap()
            capture(app, "log-\(name)-\(title)")
        }
        audit(app, "log-\(name)")
        app.navigationBars["Cycle log"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Cycle"].waitForExistence(timeout: 10), app.debugDescription)
    }

    private func open(_ identifier: String, in app: XCUIApplication) {
        let row = app.buttons[identifier]
        reveal(row, in: app)
        row.tap()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<20 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, "Must be reachable: \(element)\n\(app.debugDescription)")
    }

    /// Captures the screen page by page, up to the end or eight pages.
    private func scroll(_ app: XCUIApplication, capturing name: String) {
        var previous = Data()
        for page in 1...8 {
            let shot = app.screenshot()
            guard shot.pngRepresentation != previous else { return }
            previous = shot.pngRepresentation
            attach(XCTAttachment(screenshot: shot), "\(name)-\(page)")
            app.swipeUp(velocity: .slow)
        }
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        attach(XCTAttachment(screenshot: app.screenshot()), name)
    }

    private func audit(_ app: XCUIApplication, _ name: String) {
        var findings: [String] = []
        do {
            try app.performAccessibilityAudit(for: .all) { issue in
                let element = issue.element.map { "\($0.identifier) \($0.label) \($0.frame)" } ?? "unattributed"
                findings.append("\(issue.compactDescription) | \(element)")
                return true
            }
        } catch {
            findings.append("Audit did not complete: \(error)")
        }
        let report = findings.joined(separator: "\n")
        print("CYCLE_AUDIT \(name):\n\(report)")
        attach(XCTAttachment(string: report), "audit-\(name)")
    }

    private func attach(_ attachment: XCTAttachment, _ name: String) {
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    @MainActor
    func tapAfterScrollingUp(in app: XCUIApplication) {
        for _ in 0..<20 where !isHittable { app.swipeDown() }
        tap()
    }
}
