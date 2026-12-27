import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

@MainActor
@Suite("Plan calendar: lift completion")
struct PlanCalendarLiftTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ number: Int) -> CalendarDay {
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: number)) ?? .distantPast
        return CalendarDay(date, calendar: calendar)
    }

    @Test func completedMissedAndPendingFollowWeekProgress() async throws {
        let routine = Routine(name: "Lower")
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([16, 17, 20].map { PlannedStrength(day: day($0), routineID: routine.id) })
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(goal: goal))
        let start = day(16).startDate(in: calendar).addingTimeInterval(8 * 3_600)
        try await store.save(StrengthSession(name: routine.name, startedAt: start,
                                             endedAt: start.addingTimeInterval(3_600), routineID: routine.id))
        let now = day(18).startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { now }, calendar: calendar)
        await model.load()
        let days = model.calendarWeekDays(inWeekStarting: now)
        for (number, state) in [(16, WeekDayState.strengthDone), (17, .missed), (20, .plannedStrength)] {
            let cell = try #require(days.first { $0.id == day(number) })
            #expect(cell.state == state)
            #expect(cell.state == model.weekDays.first { $0.id == day(number) }?.state)
        }
    }

    @Test func earlierWeeksUseActualCompletionAndTodayAsTheReference() async throws {
        let routine = Routine(name: "Lower")
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([9, 10, 20].map { PlannedStrength(day: day($0), routineID: routine.id) })
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(goal: goal))
        let start = day(9).startDate(in: calendar).addingTimeInterval(8 * 3_600)
        try await store.save(StrengthSession(name: routine.name, startedAt: start,
                                             endedAt: start.addingTimeInterval(3_600), routineID: routine.id))
        let now = day(18).startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { now }, calendar: calendar)
        await model.load()
        let past = model.calendarWeekDays(inWeekStarting: start)
        #expect(past.first { $0.id == day(9) }?.state == .strengthDone)
        #expect(past.first { $0.id == day(10) }?.state == .missed)
        let future = model.calendarWeekDays(inWeekStarting: day(20).startDate(in: calendar))
        #expect(future.first { $0.id == day(20) }?.state == .plannedStrength)
    }

    @Test func completionBeforeHistoryWindowIsVisible() async throws {
        let routine = Routine(name: "Lower")
        let now = day(18).startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let old = CalendarDay(now, calendar: calendar).adding(days: -150, calendar: calendar)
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
        #expect(model.calendarWeekDays(inWeekStarting: start).first { $0.id == old }?.state == .strengthDone)
        let detail = model.weekDayDetails(inWeekStarting: start).first { $0.id == old }
        #expect(detail?.activities.first?.state == "Completed")
    }

    @Test func optionalLiftsFollowTheirOwnBlock() async throws {
        let routine = Routine(name: "Mobility")
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([9, 20].map { PlannedStrength(day: day($0), routineID: routine.id) })
        let blocks = [
            TrainingBlock(focus: .strength, start: day(1), isDeclared: true, optionalRoutineIDs: [routine.id]),
            TrainingBlock(focus: .strength, start: day(15), isDeclared: true),
            TrainingBlock(focus: .strength, start: day(20), isDeclared: true, optionalRoutineIDs: [routine.id])
        ]
        let store = TestStore(routines: [routine])
        var profile = AthleteProfile(goal: goal)
        profile.declaredBlocks = blocks
        try await store.save(profile)
        let now = day(18).startDate(in: calendar)
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { now }, calendar: calendar)
        await model.load()
        for number in [9, 20] {
            let days = model.calendarWeekDays(inWeekStarting: day(number).startDate(in: calendar))
            #expect(days.first { $0.id == day(number) }?.state == .plannedOptionalStrength)
        }
    }
}
