import Domain
import Foundation
@testable import PlanPresentation
import Testing

@Suite("Running calendar editor")
struct RunningCalendarDraftTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    @Test func editingARunKeepsItsStructureAndOptionalFlag() {
        let day = CalendarDay(year: 2027, month: 1, day: 5)
        let run = PlannedRun(
            day: day, purpose: .intervals, durationMinutes: 30,
            prescription: .init(repetitions: 6, recoverySeconds: 60, intensityBasis: nil, intensityTarget: nil,
                                structure: .init(warmUpMinutes: 5, workSeconds: 120, recovery: .walk)),
            isOptional: true
        )
        var draft = RunningCalendarDraft(entry: run, today: day.startDate(in: calendar), calendar: calendar)
        draft.minutes = 35
        let saved = draft.entry(calendar: calendar)
        #expect(saved.durationMinutes == 35)
        #expect(saved.isOptional)
        #expect(saved.prescription?.structure == run.prescription?.structure)
        #expect(saved.prescription?.repetitions == 6)
    }
}
