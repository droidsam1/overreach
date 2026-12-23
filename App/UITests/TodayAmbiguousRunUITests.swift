import XCTest

@MainActor
final class TodayAmbiguousRunUITests: XCTestCase {
    func testAmbiguousRunRemainsVisibleWithReviewActionInSupportedLocales() {
        continueAfterFailure = false
        let locales = [
            ("en", "Review today's run", "Distance", "Run details", "Easy run", "Link a recorded run to your plan",
             "Review the run before updating your plan.",
             "This run is recorded. Choose a matching plan entry below, or leave the entries unchanged."),
            ("es", "Revisa la carrera de hoy", "Distancia", "Detalles de la carrera", "Rodaje suave",
             "Vincular una carrera registrada al plan", "Revisa la carrera antes de actualizar tu plan.",
             "La carrera está registrada. Elige abajo una sesión del plan que coincida, o deja las sesiones sin cambios."),
            ("gl", "Revisa a carreira de hoxe", "Distancia", "Detalles da carreira", "Carreira suave",
             "Vincular unha carreira rexistrada ao plan", "Revisa a carreira antes de actualizar o teu plan.",
             "A carreira está rexistrada. Escolle abaixo unha sesión do plan que coincida ou deixa as sesións sen cambios."),
        ]

        for (locale, reviewTitle, distanceLabel, detailsTitle, easyRunTitle, linkTitle, reviewCopy, explanation) in locales {
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-testing", "-ui-testing-today-ambiguous-run", "-AppleLanguages", "(\(locale))",
                "-AppleLocale", locale == "en" ? "en_US" : locale == "es" ? "es_ES" : "gl_ES",
            ]
            app.launch()

            let review = app.buttons[reviewTitle]
            XCTAssertTrue(review.waitForExistence(timeout: 10), "The review action appears in \(locale)")
            let summary = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", distanceLabel, "5 km")
            ).firstMatch
            XCTAssertTrue(summary.waitForExistence(timeout: 5), "The run summary remains visible in \(locale)")
            XCTAssertTrue(app.staticTexts.matching(identifier: "today.verdict").firstMatch.exists)
            XCTAssertTrue(app.staticTexts[reviewCopy].exists)
            XCTAssertTrue(app.staticTexts[explanation].exists)

            review.tap()
            XCTAssertTrue(app.navigationBars[detailsTitle].waitForExistence(timeout: 5))
            let linkDisclosure = app.buttons[linkTitle]
            XCTAssertTrue(linkDisclosure.waitForExistence(timeout: 5))
            linkDisclosure.tap()
            let candidates = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", easyRunTitle))
            XCTAssertEqual(candidates.count, 2, "Both compatible plan links are reviewable in \(locale)")
            app.terminate()
        }
    }
}
