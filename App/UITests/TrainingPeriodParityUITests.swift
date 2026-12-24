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
            let firstDay = calendar.component(.weekday, from: today) == calendar.firstWeekday
            let calendarCount = firstDay ? "0" : "1"
            let blockCount = firstDay ? "1" : "0"
            let blockWeek = 3
            let blockWeekStart = calendar.date(byAdding: .day, value: firstDay ? -1 : 0, to: today) ?? today
            let sessions = language == "en" ? "of 2 sessions" : language == "es" ? "de 2 sesiones" : "de 2 sesións"
            let calendarLabel = "\(calendarCount) \(sessions)"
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

            assertVisible(app, label: calendarLabel)
            let train = app.tabBars.buttons.element(boundBy: 1)
            XCTAssertTrue(train.waitForExistence(timeout: 10))
            train.tap()
            let weeklyCount = app.staticTexts[weekLabel.replacingOccurrences(of: "1", with: calendarCount)]
            XCTAssertTrue(weeklyCount.waitForExistence(timeout: 10))

            app.tabBars.buttons.element(boundBy: 3).tap()
            let spoken = language == "en" ? "done this week" : language == "es"
                ? "hechas esta semana" : "feitas esta semana"
            assertVisible(app, label: "\(calendarLabel) \(spoken)")

            let recovery = app.tabBars.buttons.element(boundBy: 4)
            recovery.tap()
            let progress = app.buttons["recovery.progress"]
            for _ in 0..<5 where !progress.isHittable { app.swipeUp() }
            XCTAssertTrue(progress.waitForExistence(timeout: 10))
            XCTAssertTrue(progress.label.contains(progressLink))
            progress.tap()
            let disclosure = app.buttons["progress.block.disclosure"]
            for _ in 0..<8 where !disclosure.isHittable { app.swipeUp() }
            XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
            XCTAssertTrue(disclosure.label.contains(elapsedLabel))
            disclosure.tap()
            let periodRow = app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", periodLabel,
                            weekCount.replacingOccurrences(of: "1", with: blockCount))
            ).firstMatch
            for _ in 0..<5 where !periodRow.isHittable { app.swipeUp() }
            XCTAssertTrue(periodRow.waitForExistence(timeout: 10))
            app.terminate()
        }
    }

    private func assertVisible(_ app: XCUIApplication, label: String) {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        for _ in 0..<5 where !row.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(row.exists, "Expected \(label)")
    }
}
