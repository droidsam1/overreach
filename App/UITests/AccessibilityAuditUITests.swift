import XCTest

/// Audits seeded primary screens using XCTest's accessibility diagnostics.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private let exceptionsURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("AccessibilityAuditAllowlist.json")

    func testSeededScreensAcrossAppearanceAndTextSizes() throws {
        let exceptions = try loadExceptions()
        for appearance in ["light", "dark"] {
            for textSize in ["default", "accessibility"] {
                audit(appearance: appearance, textSize: textSize, exceptions: exceptions)
            }
        }
    }

    private func audit(appearance: String, textSize: String, exceptions: [String]) {
        let app = XCUIApplication()
        let category = textSize == "accessibility" ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"
        let config = "\(ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "simulator")/\(appearance)/\(textSize)"
        app.launchArguments = [
            "-ui-testing", "-ui-testing-baseline", "-ui-testing-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", category,
        ]
        app.launch()
        audit(app, screen: "Today", config: config, exceptions: exceptions)

        app.terminate()
        app.launch()
        let train = app.tabBars.buttons["Train"]
        XCTAssertTrue(train.waitForExistence(timeout: 10), config)
        train.tap()
        app.buttons["Start empty session"].tap()
        app.buttons["Add exercise"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), app.debugDescription)
        search.tap()
        search.typeText("Bench Press (Barbell)")
        let benchPress = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Bench Press (Barbell)"))
            .firstMatch
        XCTAssertTrue(benchPress.waitForExistence(timeout: 5), app.debugDescription)
        benchPress.tap()
        audit(app, screen: "Train active set", config: config, exceptions: exceptions)

        app.terminate()
        app.launchArguments = [
            "-ui-testing", "-ui-testing-baseline", "-ui-testing-plan", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-settings.appearance", appearance, "-UIPreferredContentSizeCategoryName", category,
        ]
        app.launch()
        app.tabBars.buttons["History"].tap()
        audit(app, screen: "History", config: config, exceptions: exceptions)

        app.terminate()
        app.launch()
        app.tabBars.buttons["Plan"].tap()
        audit(app, screen: "Plan", config: config, exceptions: exceptions)
        let planDetail = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Current block")).firstMatch
        if planDetail.waitForExistence(timeout: 3) {
            planDetail.tap()
            audit(app, screen: "Plan current block", config: config, exceptions: exceptions)
        }
        app.terminate()
        app.launch()
        app.tabBars.buttons["Plan"].tap()
        let runningGoal = app.buttons["Goal"]
        if runningGoal.waitForExistence(timeout: 3) {
            runningGoal.tap()
            let progress = app.buttons["Running goal progress"]
            if progress.waitForExistence(timeout: 5) {
                progress.tap()
                audit(app, screen: "Running intensity", config: config, exceptions: exceptions)
            }
        }

        app.terminate()
        app.launch()
        app.tabBars.buttons["Recovery"].tap()
        audit(app, screen: "Trends", config: config, exceptions: exceptions)

        app.terminate()
        app.launch()
        let today = app.tabBars.buttons["Today"]
        XCTAssertTrue(today.waitForExistence(timeout: 10), app.debugDescription)
        today.tap()
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5), app.debugDescription)
        settings.tap()
        audit(app, screen: "Settings", config: config, exceptions: exceptions)

        app.terminate()
        app.launch()
        let todayForGarmin = app.tabBars.buttons["Today"]
        XCTAssertTrue(todayForGarmin.waitForExistence(timeout: 10), app.debugDescription)
        todayForGarmin.tap()
        let settingsForGarmin = app.buttons["Settings"]
        XCTAssertTrue(settingsForGarmin.waitForExistence(timeout: 5), app.debugDescription)
        settingsForGarmin.tap()
        let garmin = app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", "Garmin")).firstMatch
        if garmin.waitForExistence(timeout: 5) {
            garmin.tap()
            if app.buttons["Get started"].waitForExistence(timeout: 5) { app.buttons["Get started"].tap() }
            audit(app, screen: "Garmin setup", config: config, exceptions: exceptions)
        }

        app.terminate()
    }

    private func audit(_ app: XCUIApplication, screen: String, config: String, exceptions: [String]) {
        let identifier = "\(screen)|\(config)"
        var findings: [String] = []
        do {
            try app.performAccessibilityAudit(for: .all) { issue in
                let element = issue.element
                let elementName = element?.identifier.isEmpty == false ? element?.identifier : element?.label
                let signature = "\(identifier)|\(issue.auditType.rawValue)|\(elementName ?? "")"
                let detail = "\(signature) — \(issue)"
                findings.append(detail)
                print("ACCESSIBILITY_FINDING: \(detail)")
                return exceptions.contains(signature)
            }
        } catch {
            let attachment = XCTAttachment(string: findings.joined(separator: "\n"))
            attachment.name = "Accessibility findings — \(identifier)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTFail("Accessibility audit failed for \(identifier): \(error)")
        }
    }

    private func loadExceptions() throws -> [String] {
        let data = try Data(contentsOf: exceptionsURL)
        let decoded = try JSONDecoder().decode(Allowlist.self, from: data)
        XCTAssertEqual(decoded.issue, "https://github.com/droidsam1/overreach/issues/837")
        return decoded.exceptions
    }

    private struct Allowlist: Decodable {
        let issue: String
        let exceptions: [String]
    }
}
