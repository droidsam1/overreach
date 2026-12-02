import XCTest

/// Drives the real app (in-memory data, see `AppContainer.uiTesting()`) through flows that unit tests on models
/// cannot see: a button that renders but does nothing, a sheet that never opens.
@MainActor
final class TrainFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launchTrain(extraArguments: [String] = []) {
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extraArguments
        app.launch()
        let train = app.tabBars.buttons["Train"]
        XCTAssertTrue(train.waitForExistence(timeout: 10))
        train.tap()
    }

    /// Regression: with no exercise yet, "Add exercise" did nothing.
    func testAddExerciseToAnEmptySession() {
        launchTrain()
        app.buttons["Start empty session"].tap()

        let addExercise = app.buttons["Add exercise"]
        XCTAssertTrue(addExercise.waitForExistence(timeout: 5), "An empty session offers Add exercise")
        addExercise.tap()

        let picker = app.navigationBars["Add exercise"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "Add exercise opens the exercise picker")

        app.buttons["Bench Press (Barbell)"].tap()
        XCTAssertTrue(app.buttons["Add set"].waitForExistence(timeout: 5), "The picked exercise joins the session")
        XCTAssertFalse(picker.exists, "The picker closes after picking")
    }

    /// Adding a second exercise works the same once the session has sets.
    func testAddASecondExercise() {
        launchTrain()
        app.buttons["Start empty session"].tap()
        for name in ["Bench Press (Barbell)", "Bent Over Row (Barbell)"] {
            let addExercise = app.buttons["Add exercise"]
            for _ in 0..<6 where !addExercise.isHittable { app.swipeUp() }
            addExercise.tap()
            XCTAssertTrue(app.navigationBars["Add exercise"].waitForExistence(timeout: 5))
            app.buttons[name].tap()
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5), "\(name) joins the session")
        }
    }

    func testLoadIncrementUpdatesTheTargetInTheSameWorkout() {
        launchTrain(extraArguments: ["-ui-testing-equipment"])
        app.buttons["Start empty session"].tap()
        let addExercise = app.buttons["Add exercise"]
        XCTAssertTrue(addExercise.waitForExistence(timeout: 5))
        addExercise.tap()

        let search = app.searchFields.firstMatch
        if search.waitForExistence(timeout: 3), search.isHittable {
            search.tap()
            search.typeText("Seated Row")
        }
        let row = app.buttons["Seated Row (Cable)"]
        for _ in 0..<8 where !row.isHittable { app.swipeUp() }
        XCTAssertTrue(row.isHittable)
        row.tap()

        let adjust = app.descendants(matching: .any).matching(identifier: "workout.adjust.load").firstMatch
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(target(containing: "47.5 kg").exists)
        adjust.tap()
        let adjustment = app.navigationBars["Load unavailable"]
        XCTAssertTrue(adjustment.waitForExistence(timeout: 5))
        let edit = app.descendants(matching: .any).matching(identifier: "workout.edit.increment").firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(target(containing: "47.5 kg").exists)

        adjust.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let increment = app.textFields["Load increment"]
        XCTAssertTrue(increment.waitForExistence(timeout: 5))
        increment.tap()
        let clear = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3)
        increment.typeText(clear + "5")
        app.buttons["Save"].tap()
        XCTAssertTrue(target(containing: "45 kg × 8/8/8").waitForExistence(timeout: 5))
    }

    private func target(containing text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Target: " + text)).firstMatch
    }
}
