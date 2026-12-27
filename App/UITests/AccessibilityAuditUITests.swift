import XCTest

/// Audits seeded primary screens using XCTest's accessibility diagnostics.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private var exceptionsURL: URL {
        get throws {
            guard let url = Bundle(for: Self.self).url(forResource: "AccessibilityAuditAllowlist", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return url
        }
    }

    func testSeededScreensLightDefault() throws {
        auditSeededScreens(appearance: "light", textSize: "default")
    }

    func testSeededScreensDarkDefault() throws {
        auditSeededScreens(appearance: "dark", textSize: "default")
    }

    func testSeededScreensLightAccessibilityText() throws {
        auditSeededScreens(appearance: "light", textSize: "accessibility")
    }

    func testSeededScreensDarkAccessibilityText() throws {
        auditSeededScreens(appearance: "dark", textSize: "accessibility")
    }

    private func auditSeededScreens(appearance: String, textSize: String) {
        continueAfterFailure = false
        let exceptions: [Exception]
        do {
            exceptions = try loadExceptions()
        } catch {
            XCTFail("Unable to load accessibility exceptions: \(error)")
            return
        }
        collectedFailures = []
        audit(appearance: appearance, textSize: textSize, exceptions: exceptions)
        XCTAssertTrue(collectedFailures.isEmpty, collectedFailures.joined(separator: "\n"))
    }

    private func audit(appearance: String, textSize: String, exceptions: [Exception]) {
        let app = XCUIApplication()
        let category = textSize == "accessibility" ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let device = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "simulator"
        let config = "\(device)/\(appearance)/\(textSize)"
        launch(app, appearance: appearance, category: category, plan: true)
        require(app.staticTexts["today.verdict"], "Today recommendation", app)
        audit(app, screen: "Today", config: config, exceptions: exceptions)
        let weekSummary = app.descendants(matching: .any)["today.week.progress.summary"]
        reveal(weekSummary, in: app)
        XCTAssertFalse(weekSummary.label.isEmpty, "Week progress must have an accessible summary")

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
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
        audit(app, screen: "Train active set", config: config, exceptions: exceptions)

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
        tap(app.tabBars.buttons["History"], app)
        require(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Baseline strength")).firstMatch,
                "Seeded History session", app)
        audit(app, screen: "History", config: config, exceptions: exceptions)

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
        tap(app.tabBars.buttons["Plan"], app)
        let currentBlock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Current block")).firstMatch
        reveal(currentBlock, in: app)
        audit(app, screen: "Plan", config: config, exceptions: exceptions)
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
        audit(app, screen: "Plan current block", config: config, exceptions: exceptions)

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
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
        audit(app, screen: "Running intensity", config: config, exceptions: exceptions)

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
        tap(app.tabBars.buttons["Recovery"], app)
        require(app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Recovery")).firstMatch,
                "Loaded recovery summary", app)
        audit(app, screen: "Trends", config: config, exceptions: exceptions)

        app.terminate()
        launch(app, appearance: appearance, category: category, plan: true)
        tap(app.buttons["Settings"], app)
        require(app.navigationBars["Settings"], "Settings screen", app)
        audit(app, screen: "Settings", config: config, exceptions: exceptions)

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
        audit(app, screen: "Garmin setup", config: config, exceptions: exceptions)
        app.terminate()
    }

    private func launch(_ app: XCUIApplication, appearance: String, category: String, plan: Bool) {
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

    private var usedExceptions: [Int: Int] = [:]
    private var collectedFailures: [String] = []

    private func audit(_ app: XCUIApplication, screen: String, config: String, exceptions: [Exception]) {
        usedExceptions = [:]
        auditViewport(app, screen: screen, config: config, exceptions: exceptions)
        for (index, exception) in exceptions.enumerated() where exception.matches(screen: screen, config: config) {
            if exception.unattributedReason != nil || exception.viewportDependent == true { continue }
            if usedExceptions[index, default: 0] == 0 {
                collectedFailures.append("Stale exception on \(screen)|\(config): \(exception.detail)")
            }
        }
    }

    private func auditViewport(_ app: XCUIApplication, screen: String, config: String, exceptions: [Exception]) {
        let identifier = "\(screen)|\(config)"
        var findings: [String] = []
        var unlisted: [String] = []
        let previousExceptions = usedExceptions
        for attempt in 0..<3 {
        do {
            try app.performAccessibilityAudit(for: .all) { issue in
                let element = issue.element
                if let element {
                    var viewport = app.frame
                    let statusBar = app.statusBars.firstMatch
                    if statusBar.exists, statusBar.frame.intersects(viewport) {
                        let top = max(viewport.minY, statusBar.frame.maxY)
                        viewport.size.height -= top - viewport.minY
                        viewport.origin.y = top
                    }
                    let tabBar = app.tabBars.firstMatch
                    let isTab = !element.label.isEmpty
                        && app.tabBars.buttons.matching(NSPredicate(format: "label == %@", element.label)).firstMatch.exists
                    if tabBar.exists, tabBar.frame.intersects(viewport) {
                        viewport.size.height = min(viewport.height, tabBar.frame.minY - viewport.minY)
                    }
                    if !isTab && !element.frame.intersects(viewport) { return true }
                }
                let identity = element?.identifier ?? ""
                let label = element?.label ?? ""
                let detail = issue.detailedDescription
                let parts = config.split(separator: "/").map(String.init)
                let match = exceptions.indices.first { index in
                    let exception = exceptions[index]
                    return self.usedExceptions[index, default: 0] < exception.maximumOccurrences
                        && exception.screen == screen
                        && parts.count == 3 && exception.device == parts[0]
                        && exception.appearance == parts[1] && exception.textSize == parts[2]
                        && exception.auditType == UInt64(issue.auditType.rawValue)
                        && exception.observations.contains {
                            $0.matches(label: label, identifier: element?.identifier)
                        }
                        && exception.detail == detail
                }
                let frame = element?.frame ?? .zero
                let location = "\(Int(frame.minX)),\(Int(frame.minY)),\(Int(frame.width)),\(Int(frame.height))"
                let type = element.map { String(describing: $0.elementType) } ?? "unknown"
                let finding = "\(identifier)|\(issue.auditType.rawValue)|type:\(type)|frame:\(location)|"
                    + "\(identity)|\(label)|\(detail)"
                findings.append(finding)
                print("ACCESSIBILITY_FINDING: \(finding)")
                if element == nil {
                    print("ACCESSIBILITY_HIERARCHY_BEGIN: \(identifier)\n\(app.debugDescription)\n"
                        + "ACCESSIBILITY_HIERARCHY_END: \(identifier)")
                    let hierarchy = XCTAttachment(string: app.debugDescription)
                    hierarchy.name = "Accessibility hierarchy — \(identifier)"
                    hierarchy.lifetime = .keepAlways
                    self.add(hierarchy)
                    let screenshot = XCTAttachment(screenshot: app.screenshot())
                    screenshot.name = "Accessibility screenshot — \(identifier)"
                    screenshot.lifetime = .keepAlways
                    self.add(screenshot)
                }
                if let match {
                    self.usedExceptions[match, default: 0] += 1
                } else {
                    unlisted.append(finding)
                }
                // Report all unlisted findings together after XCTest completes the audit.
                return true
            }
            break
        } catch {
            if attempt < 2 && (error as NSError).code == -56 {
                usedExceptions = previousExceptions
                Thread.sleep(forTimeInterval: 2)
                findings.removeAll()
                unlisted.removeAll()
                continue
            }
            let attachment = XCTAttachment(string: findings.joined(separator: "\n"))
            attachment.name = "Accessibility findings — \(identifier)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTFail("Accessibility audit failed for \(identifier): \(error)")
            break
        }
        }
        collectedFailures.append(contentsOf: unlisted)
    }

    private func loadExceptions() throws -> [Exception] {
        let data = try Data(contentsOf: exceptionsURL)
        let decoded = try JSONDecoder().decode(Allowlist.self, from: data)
        XCTAssertEqual(decoded.issue, "https://github.com/droidsam1/overreach/issues/837")
        XCTAssertEqual(Set(decoded.exceptions).count, decoded.exceptions.count, "Duplicate audit exceptions are ambiguous")
        let screens = ["Today", "Today week", "Train active set", "History", "Plan", "Plan current block",
                       "Running intensity", "Trends", "Settings", "Garmin setup"]
        let devices = ["iPhone17,3", "iPhone17,4"]
        for exception in decoded.exceptions {
            XCTAssertTrue(screens.contains(exception.screen), "Unknown audit screen: \(exception.screen)")
            XCTAssertTrue(devices.contains(exception.device), "Unknown audit device: \(exception.device)")
            XCTAssertTrue(["light", "dark"].contains(exception.appearance), "Unknown audit appearance")
            XCTAssertTrue(["default", "accessibility"].contains(exception.textSize), "Unknown audit text size")
            XCTAssertGreaterThan(exception.maximumOccurrences, 0, "An exception needs a positive occurrence limit")
            XCTAssertFalse(exception.detail.isEmpty, "An exception needs the exact audit description")
            XCTAssertFalse(exception.observations.isEmpty, "An exception needs exact element observations")
            if exception.viewportDependent == true {
                XCTAssertFalse(exception.viewportReason?.isEmpty ?? true, "Viewport-dependent findings need a reason")
            }
            if exception.unattributedReason == nil {
                XCTAssertEqual(exception.maximumOccurrences, 1, "Each exact observation must be consumed once")
            } else {
                XCTAssertLessThanOrEqual(exception.maximumOccurrences, 20, "Unattributed findings must remain bounded")
            }
            for observation in exception.observations {
                if let reason = exception.unattributedReason {
                    XCTAssertFalse(reason.isEmpty, "Unattributed findings need a documented reason")
                    XCTAssertTrue(observation.elementIdentifier?.isEmpty ?? true)
                    continue
                }
                XCTAssertFalse((observation.elementIdentifier ?? observation.identifierPattern)?.isEmpty ?? true,
                               "Exceptions require a nonempty stable element identifier")
                XCTAssertFalse(observation.label.isEmpty, "Exceptions require an exact visible label")
            }
        }
        return decoded.exceptions
    }

    private struct Allowlist: Decodable { let issue: String; let exceptions: [Exception] }

    private struct Exception: Decodable, Hashable {
        let screen: String
        let device: String
        let appearance: String
        let textSize: String
        let auditType: UInt64
        let observations: [Observation]
        let detail: String
        let maximumOccurrences: Int
        let unattributedReason: String?
        let viewportDependent: Bool?
        let viewportReason: String?

        func matches(screen: String, config: String) -> Bool {
            let parts = config.split(separator: "/").map(String.init)
            return self.screen == screen && parts.count == 3 && device == parts[0]
                && appearance == parts[1] && textSize == parts[2]
        }
    }

    private struct Observation: Decodable, Hashable {
        let elementIdentifier: String?
        let label: String
        let labelPattern: String?
        let identifierPattern: String?

        func matches(label actual: String, identifier: String?) -> Bool {
            if let identifierPattern {
                guard let identifier, identifier.range(of: identifierPattern, options: .regularExpression) != nil else { return false }
            } else if elementIdentifier != identifier {
                return false
            }
            if let labelPattern {
                return actual.range(of: labelPattern, options: .regularExpression) != nil
            }
            return label == actual
        }
    }
}
