import XCTest

@MainActor
final class GarminSetupUITests: XCTestCase {
    func testCreateKeyStepsStayOrderedAndReadableInBothAppearances() {
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                "-settings.appearance", appearance,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
            app.launch()

            let settings = app.buttons["Settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 10), "Today opens Settings")
            settings.tap()
            let connectGarmin = app.buttons.matching(
                NSPredicate(format: "label CONTAINS[cd] %@", "Garmin")
            ).firstMatch
            for _ in 0..<12 where !connectGarmin.exists {
                app.swipeUp()
            }
            XCTAssertTrue(connectGarmin.waitForExistence(timeout: 10), "Settings offers Garmin setup")
            for _ in 0..<8 where !connectGarmin.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(connectGarmin.isHittable, "Garmin setup is reachable in Settings")
            tapVisiblePart(of: connectGarmin, in: app)
            let getStarted = app.buttons["Get started"]
            XCTAssertTrue(getStarted.waitForExistence(timeout: 5), "Garmin setup opens\n\(app.debugDescription)")
            getStarted.tap()

            let firstStep = app.descendants(matching: .any)["Step 1"]
            XCTAssertTrue(firstStep.waitForExistence(timeout: 10), "Step 1 is exposed in \(appearance) mode")
            let labels = (1...4).map { number in
                app.descendants(matching: .any).matching(
                    NSPredicate(format: "label == %@", "Step \(number)")
                ).firstMatch
            }
            for label in labels {
                XCTAssertTrue(label.exists, "All four numbered instructions remain available in \(appearance) mode")
            }
            XCTAssertEqual(labels.map { "\($0.label). \($0.value as? String ?? "")" }, [
                "Step 1. Sign in to Garmin Connect if it asks.",
                "Step 2. Tap Create Key and accept the terms.",
                "Step 3. Choose 1 year as the expiry: one less thing to renew.",
                "Step 4. Tap Copy, then Done to come back here.",
            ])

            let openGarmin = app.buttons["Open Garmin Connect"]
            let alreadyHaveKey = app.buttons["I already have a key"]
            XCTAssertTrue(openGarmin.exists, "Open action keeps its full label in \(appearance) mode")
            XCTAssertTrue(alreadyHaveKey.exists, "Existing-key action keeps its full label in \(appearance) mode")
            XCTAssertTrue(openGarmin.isHittable, "Open Garmin Connect is reachable in \(appearance) mode")
            XCTAssertTrue(alreadyHaveKey.isHittable, "I already have a key is reachable in \(appearance) mode")

            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Garmin create key steps - \(appearance)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.terminate()
        }
    }

    /// At accessibility sizes the row is taller than the space left above the tab bar, so its center, where
    /// `tap()` lands, can be behind the bar. Same approach as `AccessibilityAuditUITests`.
    private func tapVisiblePart(of element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<3 where element.frame.midY > app.frame.midY + 120 {
            app.swipeUp(velocity: .slow)
        }
        let appFrame = app.frame
        var viewport = appFrame
        if app.tabBars.firstMatch.exists {
            viewport.size.height = min(viewport.height, app.tabBars.firstMatch.frame.minY - viewport.minY)
        }
        let visible = element.frame.intersection(viewport)
        XCTAssertFalse(visible.isNull || visible.isEmpty, "Garmin connection must be visible")
        app.coordinate(withNormalizedOffset: CGVector(
            dx: (visible.midX - appFrame.minX) / appFrame.width,
            dy: (visible.midY - appFrame.minY) / appFrame.height
        )).tap()
    }
}
