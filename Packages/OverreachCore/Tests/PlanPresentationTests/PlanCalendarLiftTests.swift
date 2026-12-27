import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

@MainActor
struct PlanCalendarLiftTests {
    @Test func completionBeforeHistoryWindowIsVisibleInDetails() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let old = CalendarDay(now, calendar: calendar).adding(days: -150, calendar: calendar)
        let routine = Routine(name: "Lower")
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([PlannedStrength(day: old, routineID: routine.id)])
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(goal: goal))
        let start = old.startDate(in: calendar).addingTimeInterval(8 * 3_600)
        try await store.save(StrengthSession(name: routine.name, startedAt: start,
                                             endedAt: start.addingTimeInterval(3_600), routineID: routine.id))
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { now }, calendar: calendar)
        await model.load()
        let detail = model.weekDayDetails(inWeekStarting: start).first { $0.id == old }
        #expect(detail?.activities.first?.state == "Completed")
    }
}
