import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private struct CalendarStrengthSource: RecordedStrengthSource {
    let activity: RecordedStrengthActivity
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] {
        (start...end).contains(activity.startedAt) ? [activity] : []
    }
}

@MainActor
@Suite("Plan calendar: recorded strength")
struct PlanCalendarStrengthTests {
    @Test func unplannedRecordedLiftDoesNotReadAsRest() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        let now = Date(timeIntervalSince1970: 1_790_172_800)
        let day = CalendarDay(now, calendar: calendar).adding(days: -1, calendar: calendar)
        let start = day.startDate(in: calendar).addingTimeInterval(10 * 3_600)
        let source = CalendarStrengthSource(activity: RecordedStrengthActivity(
            id: "lift", source: .garmin, startedAt: start, durationSeconds: 1_800
        ))
        let store = TestStore()
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar, recordedStrength: source
        )
        await model.load()

        let cell = try #require(model.calendarWeekDays(inWeekStarting: now).first { $0.id == day })
        #expect(cell.state == .strengthDone)
        #expect(cell.recordedSports == [.strength])
        #expect(!cell.accessibilityLabel.contains("Rest, not logged"))
    }
}
