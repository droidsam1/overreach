import XCTest

@MainActor
final class TodayAmbiguousRunUITests: XCTestCase {
    func testAmbiguousRunRemainsVisibleWithReviewActionInSupportedLocales() {
        continueAfterFailure = false
        let locales = [
            ("en", "Review today's run", "Distance", "Run details"),
            ("es", "Revisa la carrera de hoy", "Distancia", "Detalles de la carrera"),
            ("gl", "Revisa a carreira de hoxe", "Distancia", "Detalles da carreira"),
        ]

        for (locale, reviewTitle, distanceLabel, detailsTitle) in locales {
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

            review.tap()
            XCTAssertTrue(app.navigationBars[detailsTitle].waitForExistence(timeout: 5))
            app.terminate()
        }
    }
}
