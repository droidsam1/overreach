import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

/// The hybrid calendar badges runs like the week strip.
@MainActor
@Suite("Plan calendar: run badge")
struct PlanCalendarRunBadgeTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: [(-7, true, WeekRunBadge?.none), (-7, false, .missed), (7, true, .optional), (7, false, .pending)])
    func aRunBesideALift(offset: Int, isOptional: Bool, expected: WeekRunBadge?) async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let day = CalendarDay(now, calendar: calendar).adding(days: offset, calendar: calendar)
        let routine = Routine(name: "Lower")
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([PlannedStrength(day: day, routineID: routine.id)])
        goal.setRunningSchedule([PlannedRun(day: day, purpose: .easy, durationMinutes: 20, isOptional: isOptional)])
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(goal: goal))
        let fixedNow = now
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar
        )
        await model.load()

        let days = model.calendarWeekDays(inWeekStarting: day.startDate(in: calendar))
        let cell = try #require(days.first { $0.id == day })
        #expect(cell.runBadge == expected)
    }
}
