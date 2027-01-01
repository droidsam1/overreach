import XCTest

/// Audits seeded screens and fails on findings absent from the issue-linked allowlist.
/// Identifiers take precedence over labels. Unattributed findings are scoped to the screen,
/// simulator configuration and audit type because XCTest sometimes supplies no element.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private var auditFailures: [String] = []

    func testSeededDateRangeNormalization() {
        XCTAssertEqual(
            normalizedLabel("Lower is pending for the block week Jan 1\u{2009}–\u{2009}7."),
            "Lower is pending for the block week {date}\u{2009}–\u{2009}{date}."
        )
        XCTAssertEqual(normalizedLabel("Jan 1, 2027"), "{date}")
    }

    func testSeededScreensLightDefault() {
        audit(appearance: "light", textSize: "default")
    }

    func testSeededScreensDarkDefault() {
        audit(appearance: "dark", textSize: "default")
    }

    func testSeededScreensLightAccessibilityText() {
        audit(appearance: "light", textSize: "accessibility")
    }

    func testSeededScreensDarkAccessibilityText() {
        audit(appearance: "dark", textSize: "accessibility")
    }

    private func audit(appearance: String, textSize: String) {
        continueAfterFailure = false
        auditFailures = []
        let app = XCUIApplication()
        let category = textSize == "accessibility" ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let device = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "simulator"
        let config = "\(device)/\(appearance)/\(textSize)"
        launch(app, appearance: appearance, category: category)
        require(app.staticTexts["today.verdict"], "Today recommendation", app)
        report(app, screen: "Today", config: config)
        let weekSummary = app.descendants(matching: .any)["today.week.progress.summary"]
        reveal(weekSummary, in: app)
        XCTAssertFalse(weekSummary.label.isEmpty, "Week progress must have an accessible summary")

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.tabBars.buttons["Train"], app)
        let startSession = app.buttons["Start empty session"]
        XCTAssertTrue(
            startSession.waitForExistence(timeout: 10), "Empty session action must load\n\(app.debugDescription)"
        )
        reveal(startSession, in: app)
        tap(startSession, app)
        tap(app.buttons["Add exercise"], app)
        let search = app.searchFields.firstMatch
        require(search, "Exercise search", app)
        search.tap()
        search.typeText("Bench Press (Barbell)")
        let benchPress = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Bench Press (Barbell)")).firstMatch
        require(benchPress, "Seeded bench press result", app)
        benchPress.tap()
        let activeSet = app.descendants(matching: .any)["workout.set.done.working.1"]
        reveal(activeSet, in: app)
        require(activeSet, "Active workout set", app)
        report(app, screen: "Train active set", config: config)

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.tabBars.buttons["History"], app)
        require(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Baseline strength")).firstMatch,
                "Seeded History session", app)
        report(app, screen: "History", config: config)

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.tabBars.buttons["Plan"], app)
        let currentBlock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Current block")).firstMatch
        reveal(currentBlock, in: app)
        report(app, screen: "Plan", config: config)
        currentBlock.tap()
        require(app.navigationBars["Current block"], "Current block detail", app)
        let finding = "No upper-body strength sets."
        let dismiss = app.buttons["Dismiss finding: \(finding)"]
        reveal(dismiss, in: app)
        let findingWithEvidence = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", finding, "Evidence: coaching heuristic"
        )).firstMatch
        XCTAssertTrue(findingWithEvidence.waitForExistence(timeout: 10), "Current block finding and evidence must exist")
        require(dismiss, "Current block finding action", app)
        report(app, screen: "Plan current block", config: config)

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.tabBars.buttons["Plan"], app)
        let goal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Goal")).firstMatch
        reveal(goal, in: app)
        tap(goal, app)
        let runningGoal = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Running goal")).firstMatch
        reveal(runningGoal, in: app)
        runningGoal.tap()
        require(app.navigationBars["Running goal"], "Running goal editor", app)
        let progress = app.buttons["Running goal progress"]
        reveal(progress, in: app)
        progress.tap()
        require(app.navigationBars["Running goal progress"], "Running goal progress detail", app)
        let intensity = app.staticTexts["Training intensity"]
        XCTAssertTrue(intensity.waitForExistence(timeout: 10), "Training intensity section must exist\n\(app.debugDescription)")
        reveal(intensity, in: app)
        let intensityContent = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH[cd] %@", "Easy:")
        ).firstMatch
        XCTAssertTrue(
            intensityContent.waitForExistence(timeout: 10),
            "Training intensity evidence must exist\n\(app.debugDescription)"
        )
        reveal(intensity, in: app)
        reveal(intensityContent, in: app)
        report(app, screen: "Running intensity", config: config)

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.tabBars.buttons["Recovery"], app)
        require(app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Recovery")).firstMatch,
                "Loaded recovery summary", app)
        report(app, screen: "Trends", config: config)

        app.terminate()
        launch(app, appearance: appearance, category: category)
        tap(app.buttons["Settings"], app)
        require(app.navigationBars["Settings"], "Settings screen", app)
        report(app, screen: "Settings", config: config)

        let garmin = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[cd] %@", "Connect Garmin")).firstMatch
        reveal(garmin, in: app)
        for _ in 0..<3 where garmin.frame.midY > app.frame.midY + 120 {
            app.swipeUp(velocity: .slow)
        }
        let appFrame = app.frame
        var viewport = appFrame
        if app.tabBars.firstMatch.exists {
            viewport.size.height = min(viewport.height, app.tabBars.firstMatch.frame.minY - viewport.minY)
        }
        let visibleGarmin = garmin.frame.intersection(viewport)
        XCTAssertFalse(visibleGarmin.isNull || visibleGarmin.isEmpty, "Garmin connection must be visible")
        app.coordinate(withNormalizedOffset: CGVector(
            dx: (visibleGarmin.midX - appFrame.minX) / appFrame.width,
            dy: (visibleGarmin.midY - appFrame.minY) / appFrame.height
        )).tap()
        let getStarted = app.buttons["Get started"]
        reveal(getStarted, in: app)
        getStarted.tap()
        let firstStep = app.descendants(matching: .any)["Step 1"]
        reveal(firstStep, in: app)
        require(firstStep, "Garmin setup instructions", app)
        report(app, screen: "Garmin setup", config: config)
        app.terminate()
        XCTAssertTrue(auditFailures.isEmpty, auditFailures.joined(separator: "\n"))
    }

    private func launch(_ app: XCUIApplication, appearance: String, category: String) {
        app.launchArguments = [
            "-ui-testing", "-ui-testing-baseline", "-ui-testing-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", category,
        ]
        app.launch()
    }

    private func tap(_ element: XCUIElement, _ app: XCUIApplication, _ message: String = "Required control is reachable") {
        require(element, message, app)
        element.tap()
    }

    private func require(_ element: XCUIElement, _ message: String, _ app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(message)\n\(app.debugDescription)")
        XCTAssertTrue(element.isHittable, "\(message) must be visible and reachable\n\(app.debugDescription)")
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !element.isHittable { app.swipeUp() }
        require(element, "Required control is reachable after scrolling", app)
    }

    private struct AllowedFinding: Decodable {
        let issue: String
        let reason: String
        let maximumCount: Int?
    }

    private func normalizedLabel(_ label: String) -> String {
        // Seeded screens still display dates relative to the simulator's current day.
        let month = #"(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)"#
        let range = #"\b"# + month + #" \d{1,2}(?:, \d{4})?(\s*[–-]\s*)"#
            + #"(?:"# + month + #" )?\d{1,2}(?:, \d{4})?\b"#
        let normalized = label.replacingOccurrences(
            of: range, with: "{date}$1{date}", options: .regularExpression
        )
        return normalized.replacingOccurrences(
            of: #"\b"# + month + #" \d{1,2}, \d{4}\b"#,
            with: "{date}", options: .regularExpression
        )
    }

    func testNormalizesSeededDateRanges() {
        XCTAssertEqual(
            normalizedLabel("Lower is pending for the block week Jan 1 – 7."),
            "Lower is pending for the block week {date} – {date}."
        )
        XCTAssertEqual(normalizedLabel("Dec 29, 2026 – Jan 4, 2027"), "{date} – {date}")
        XCTAssertEqual(normalizedLabel("Set 3 of 5"), "Set 3 of 5")
    }

    private func report(_ app: XCUIApplication, screen: String, config: String) {
        let identifier = "\(screen)|\(config)"
        guard let url = Bundle(for: Self.self).url(forResource: "AccessibilityAllowlist", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let allowed = try? JSONDecoder().decode([String: AllowedFinding].self, from: data) else {
            XCTFail("Accessibility allowlist is missing or invalid")
            return
        }
        var findings: [String] = []
        var completed = false
        for _ in 1...5 {
            findings = []
            do {
                try app.performAccessibilityAudit(for: .all) { issue in
                    let element = issue.element
                    let identity: String
                    if let id = element?.identifier, !id.isEmpty {
                        identity = "id:" + id.replacingOccurrences(
                            of: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}",
                            with: "{uuid}", options: .regularExpression
                        )
                    } else if let label = element?.label, !label.isEmpty {
                        identity = "label:" + self.normalizedLabel(label)
                    } else {
                        identity = "unattributed:" + issue.detailedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    let key = "\(identifier)|\(issue.auditType.rawValue)|\(identity)"
                    findings.append(key)
                    return true
                }
                completed = true
                break
            } catch {
                if error is CancellationError { break }
                Thread.sleep(forTimeInterval: 1)
            }
        }
        if !completed {
            auditFailures.append("Accessibility audit did not complete: \(identifier)")
        }
        let counts = Dictionary(grouping: findings, by: { $0 }).mapValues(\.count)
        for finding in findings {
            if let entry = allowed[finding], entry.issue.hasPrefix("https://github.com/droidsam1/overreach/issues/"),
               !entry.reason.isEmpty {
                if let count = counts[finding], count > (entry.maximumCount ?? 1) {
                    let maximum = entry.maximumCount ?? 1
                    let failure = "Accessibility finding exceeded observed count: \(finding) (\(count) > \(maximum))"
                    if !auditFailures.contains(failure) { auditFailures.append(failure) }
                }
                print("ACCESSIBILITY_ALLOWLISTED: \(finding) \(entry.issue)")
            } else {
                print("ACCESSIBILITY_FINDING: \(finding)")
                let failure = "Unlisted accessibility finding: \(finding)"
                if !auditFailures.contains(failure) { auditFailures.append(failure) }
            }
        }
    }
}
