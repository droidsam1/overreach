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

    private func startEmptySession() {
        launchTrain()
        let start = app.buttons["Start empty session"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "Train shows Start empty session")
        XCTAssertTrue(start.wait(for: \.isHittable, toEqual: true, timeout: 5), "Start empty session becomes tappable")
        start.tap()
    }

    /// Regression: with no exercise yet, "Add exercise" did nothing.
    func testAddExerciseToAnEmptySession() {
        startEmptySession()

        let addExercise = app.buttons["Add exercise"]
        XCTAssertTrue(addExercise.waitForExistence(timeout: 5), "An empty session offers Add exercise")
        addExercise.tap()

        let picker = app.navigationBars["Add exercise"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "Add exercise opens the exercise picker")

        app.buttons["Bench Press (Barbell)"].tap()
        XCTAssertTrue(picker.waitForNonExistence(timeout: 5), "The picker closes after picking")
        XCTAssertTrue(
            app.staticTexts["Bench Press (Barbell)"].waitForExistence(timeout: 5),
            "The picked exercise joins the session\n\(app.debugDescription)"
        )
    }

    /// Adding a second exercise works the same once the session has sets.
    func testAddASecondExercise() {
        startEmptySession()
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
        let routine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Cable row session")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 5))
        routine.tap()

        let adjust = app.descendants(matching: .any).matching(identifier: "workout.adjust.load").firstMatch
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(target(containing: "47.5 kg").exists)
        for _ in 0..<4 where !adjust.isHittable { app.swipeUp() }
        XCTAssertTrue(adjust.isHittable)
        adjust.tap()
        let adjustment = app.textFields["Available load"]
        XCTAssertTrue(adjustment.waitForExistence(timeout: 5), app.debugDescription)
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

    func testCancellingExerciseChangeKeepsAvailableLoadInput() {
        launchTrain(extraArguments: ["-ui-testing-equipment"])
        let routine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Cable row session")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 5))
        routine.tap()
        let adjust = app.buttons["workout.adjust.load"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        for _ in 0..<4 where !adjust.isHittable { app.swipeUp() }
        adjust.tap()
        let load = app.textFields["Available load"]
        XCTAssertTrue(load.waitForExistence(timeout: 5))
        load.tap()
        load.typeText("42")
        let change = app.buttons["workout.change.exercise"]
        for _ in 0..<4 where !change.isHittable { app.swipeUp() }
        change.tap()
        XCTAssertTrue(app.navigationBars["Change exercise"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Load unavailable"].tap()
        XCTAssertTrue(load.waitForExistence(timeout: 5))
        XCTAssertEqual(load.value as? String, "42")
    }
}
