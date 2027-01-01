import XCTest

@MainActor
final class ExecutionStandardUITests: XCTestCase {
    func testLocalizedHistorySetOptionAndSpokenExplanation() {
        let cases = [
            ("en", "en_US", "History", "Edit", "Different range of motion", "Usual range of motion",
             "This set stays in your log and volume, but won't guide weight progression."),
            ("es", "es_ES", "Historial", "Editar", "Rango de movimiento diferente", "Rango de movimiento habitual",
             "Esta serie se conserva en el registro y el volumen, pero no guiará la progresión de peso."),
            ("gl", "gl_ES", "Historial", "Editar", "Rango de movemento diferente", "Rango de movemento habitual",
             "Esta serie consérvase no rexistro e no volume, pero non guiará a progresión de peso.")
        ]
        for (language, locale, history, edit, option, usual, explanation) in cases {
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-testing", "-ui-testing-baseline", "-AppleLanguages", "(\(language))", "-AppleLocale", locale
            ]
            app.launch()
            let tab = app.tabBars.buttons[history]
            XCTAssertTrue(tab.waitForExistence(timeout: 15))
            tab.tap()
            let session = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", "Baseline strength")).firstMatch
            XCTAssertTrue(session.waitForExistence(timeout: 10), app.debugDescription)
            session.tap()
            let editButton = app.buttons[edit]
            XCTAssertTrue(editButton.waitForExistence(timeout: 10))
            editButton.tap()
            let menu = app.descendants(matching: .any)["history.set.options"].firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue((menu.value as? String)?.contains(usual) == true)
            XCTAssertTrue((menu.value as? String)?.contains(language == "en" ? "Working" : "Efectiva") == true)
            menu.tap()
            let toggle = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", option)).firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
            toggle.tap()
            let spoken = app.staticTexts[explanation]
            XCTAssertTrue(spoken.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue((menu.value as? String)?.contains(option) == true)
            menu.tap()
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            toggle.tap()
            XCTAssertTrue(spoken.waitForNonExistence(timeout: 5))
            XCTAssertTrue((menu.value as? String)?.contains(usual) == true)
            app.terminate()
        }
    }

    func testWorkoutSetOptionCanBeMarkedAndCleared() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let train = app.tabBars.buttons["Train"]
        XCTAssertTrue(train.waitForExistence(timeout: 15))
        train.tap()
        let start = app.buttons["Start empty session"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        app.buttons["Add exercise"].tap()
        let bench = app.buttons["Bench Press (Barbell)"]
        XCTAssertTrue(bench.waitForExistence(timeout: 5))
        bench.tap()
        let menu = app.descendants(matching: .any)["workout.set.options"].firstMatch
        for _ in 0..<6 where !menu.isHittable { app.swipeUp() }
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let toggle = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Different range of motion")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
        toggle.tap()
        let explanation = app.staticTexts["This set stays in your log and volume, but won't guide weight progression."]
        XCTAssertTrue(explanation.waitForExistence(timeout: 5), app.debugDescription)
        menu.tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.tap()
        XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
        app.terminate()
    }
}
