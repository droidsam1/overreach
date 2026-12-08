import Analytics
import Foundation
import PresentationKit
import Testing
@testable import TrendsPresentation

@Suite("Weekly load card")
struct WeeklyLoadReadingTests {
    private let format = Format(locale: Locale(identifier: "en_US"))

    @Test func showsEachDisciplineAgainstItsUsualWeekAndHowMuchWasEstimated() {
        let change = WeeklyLoadChange(
            lastWeek: 2_700, usualWeek: 1_980, walkingLastWeek: 30,
            parts: [
                .strength: WeeklyLoadPart(lastWeek: 1_260, usualWeek: 1_260),
                .running: WeeklyLoadPart(lastWeek: 1_440, usualWeek: 720),
            ],
            coverage: WeeklyLoadCoverage(
                lastWeek: .init(sessions: 6, measured: 5), usualWeeks: .init(sessions: 18, measured: 18)
            )
        )
        let reading = WeeklyLoadReading(change, format: format)
        #expect(reading.details == [
            "Lifting: 1× your usual week",
            "Running: 2× your usual week",
            "Includes walking above your usual amount.",
            "Partly estimated: 1 of 24 sessions had no effort data and use your typical effort.",
            "Evidence: coaching heuristic",
        ])
    }

    @Test func aRunningOnlyNewcomerHasNoUsualRunningWeek() {
        let change = WeeklyLoadChange(
            lastWeek: 900, usualWeek: 600,
            parts: [.strength: WeeklyLoadPart(lastWeek: 600, usualWeek: 600),
                    .running: WeeklyLoadPart(lastWeek: 300, usualWeek: 0)]
        )
        #expect(WeeklyLoadReading(change, format: format).details == [
            "Lifting: 1× your usual week", "Running: none in your usual weeks", "Evidence: coaching heuristic",
        ])
    }

    @Test func missingDataExplainsTheAbsenceButNoHistoryStaysSilent() {
        #expect(WeeklyLoadGapText.text(.noUsualWeek) == nil)
        #expect(WeeklyLoadGapText.text(.lowCoverage(measured: 1, sessions: 4))
            == "No load comparison: only 1 of 4 sessions have an effort or heart rate.")
        #expect(WeeklyLoadGapText.text(.unestimated(.running))
            == "No load comparison: some runs lack heart rate and no typical run effort is known.")
        #expect(WeeklyLoadGapText.text(.runsUnavailable) == "No load comparison: your runs could not be read.")
    }
}
