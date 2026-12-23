import XCTest

@MainActor
final class TrainingPeriodParityUITests: XCTestCase {
    func testCalendarAndBlockProgressLabelsStayDistinctInSupportedLocales() {
        continueAfterFailure = false
        let locales = [
            ("en", "en_US", "This week: 1 of 2 strength sessions", "Block week", "Through block week",
             "1 completed / 2 planned", "Progress"),
            ("es", "es_ES", "Esta semana: 1 de 2 sesiones de fuerza", "Semana de bloque",
             "Hasta la semana", "1 completadas / 2 planificadas", "Progreso"),
            ("gl", "gl_ES", "Esta semana: 1 de 2 sesións de forza", "Semana de bloque",
             "Ata a semana", "1 completadas / 2 planificadas", "Progreso"),
        ]

        for (language, locale, weekLabel, blockWeekLabel, accumulatedLabel, weekCount, progressLink) in locales {
            var calendar = Calendar.current
            calendar.locale = Locale(identifier: locale)
            let today = calendar.startOfDay(for: Date())
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
            let blockStart = calendar.date(byAdding: .day, value: -13, to: weekStart) ?? weekStart
            let blockWeek = (calendar.dateComponents([.day], from: blockStart, to: today).day ?? 0) / 7 + 1
            let blockWeekStart = calendar.date(byAdding: .day, value: (blockWeek - 1) * 7, to: blockStart) ?? blockStart
            let blockWeekEnd = calendar.date(byAdding: .day, value: 6, to: blockWeekStart) ?? blockWeekStart
            let dateStyle = Date.FormatStyle(locale: Locale(identifier: locale), calendar: calendar,
                                              timeZone: calendar.timeZone).day().month(.abbreviated).year()
            let periodLabel = "\(blockWeekLabel) \(blockWeek) · \(blockWeekStart.formatted(dateStyle))–\(blockWeekEnd.formatted(dateStyle))"
            let elapsedLabel: String
            switch language {
            case "es": elapsedLabel = "\(accumulatedLabel) \(blockWeek) del bloque: 1 de \(blockWeek * 2) sesiones planificadas acreditadas"
            case "gl": elapsedLabel = "\(accumulatedLabel) \(blockWeek) do bloque: 1 de \(blockWeek * 2) sesións planificadas acreditadas"
            default: elapsedLabel = "\(accumulatedLabel) \(blockWeek): 1 of \(blockWeek * 2) planned sessions credited"
            }
            let app = XCUIApplication()
            app.launchArguments = [
                "-ui-testing", "-ui-testing-periods", "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
            ]
            app.launch()

            let train = app.tabBars.buttons.element(boundBy: 1)
            XCTAssertTrue(train.waitForExistence(timeout: 10))
            train.tap()
            let weeklyCount = app.staticTexts[weekLabel]
            XCTAssertTrue(weeklyCount.waitForExistence(timeout: 10))

            let recovery = app.tabBars.buttons.element(boundBy: 4)
            recovery.tap()
            let progress = app.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", progressLink)
            ).firstMatch
            XCTAssertTrue(progress.waitForExistence(timeout: 10))
            for _ in 0..<4 where !progress.isHittable { app.swipeUp() }
            progress.tap()
            let blockLabel = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", elapsedLabel)
            ).firstMatch
            for _ in 0..<6 where !blockLabel.isHittable { app.swipeUp() }
            XCTAssertTrue(blockLabel.waitForExistence(timeout: 10))
            XCTAssertTrue(blockLabel.label.contains(elapsedLabel))
            blockLabel.tap()
            let periodRow = app.descendants(matching: .any).matching(
                NSPredicate(format: "label CONTAINS %@", periodLabel)
            ).firstMatch
            XCTAssertTrue(periodRow.waitForExistence(timeout: 10))
            XCTAssertTrue(periodRow.label.contains(weekCount))
            app.terminate()
        }
    }
}
