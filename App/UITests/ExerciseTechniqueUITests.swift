import XCTest

@MainActor
final class ExerciseTechniqueUITests: XCTestCase {
    func testLocalizedCuesAtAccessibilityTextSize() {
        let cases = [
            ("en", "en_US", "Settings", "Exercises", ["Setup", "Range", "Lowering", "Stability",
                                                       "Common error", "Technical stop", "Lengthened work"]),
            ("es", "es_ES", "Ajustes", "Ejercicios", ["Preparación", "Recorrido", "Descenso", "Estabilidad",
                                                      "Error común", "Límite técnico", "Trabajo en posición alargada"]),
            ("gl", "gl_ES", "Axustes", "Exercicios", ["Preparación", "Percorrido", "Descenso", "Estabilidade",
                                                      "Erro común", "Límite técnico", "Traballo en posición alongada"])
        ]
        for (language, locale, settings, exercises, titles) in cases {
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
            ]
            app.launch()
            let settingsButton = app.buttons[settings]
            XCTAssertTrue(settingsButton.waitForExistence(timeout: 15))
            settingsButton.tap()
            let exercisesButton = app.buttons[exercises]
            for _ in 0..<8 where !exercisesButton.isHittable { app.swipeUp() }
            XCTAssertTrue(exercisesButton.waitForExistence(timeout: 10))
            exercisesButton.tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            search.tap()
            search.typeText("Bench Press (Barbell)")
            let bench = app.descendants(matching: .any)["exercise.catalog.Bench Press (Barbell)"].firstMatch
            XCTAssertTrue(bench.waitForExistence(timeout: 10))
            bench.tap()
            for (index, title) in titles.enumerated() {
                let cue = app.descendants(matching: .any)["exercise.technique.cue.\(index)"].firstMatch
                for _ in 0..<12 where !cue.isHittable { app.swipeUp() }
                XCTAssertTrue(cue.waitForExistence(timeout: 10), "Missing cue \(index) for \(language)")
                XCTAssertTrue(cue.label.contains(title), "Spoken cue should begin with \(title): \(cue.label)")
            }
            app.terminate()
        }
    }
}
