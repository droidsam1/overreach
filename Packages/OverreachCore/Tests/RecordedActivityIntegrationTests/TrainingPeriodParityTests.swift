import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing
import WorkoutPresentation

@MainActor
@Suite("Training period parity across Plan and Workout")
struct TrainingPeriodParityTests {
    private let utc = TimeZone(secondsFromGMT: 0) ?? .current
    private let pivot = CalendarDay(year: 2027, month: 1, day: 20)
    private let firstRoutine = Routine(name: "Upper")
    private let secondRoutine = Routine(name: "Lower")
    private let optionalRoutine = Routine(name: "Mobility", kind: .mobility)

    private func calendar(firstWeekday: Int) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = utc
        value.firstWeekday = firstWeekday
        return value
    }

    private func date(_ day: CalendarDay, calendar: Calendar, hour: Int = 18) -> Date {
        day.startDate(in: calendar).addingTimeInterval(Double(hour) * 3_600)
    }

    private func blockWeekTitle(start: CalendarDay, week: Int, calendar: Calendar) -> String {
        let first = start.adding(days: (week - 1) * 7, calendar: calendar)
        let last = first.adding(days: 6, calendar: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let firstDate = first.startDate(in: calendar).formatted(style)
        let lastDate = last.startDate(in: calendar).formatted(style)
        return "Block week \(week) · \(firstDate)–\(lastDate)"
    }

    @Test(arguments: Array(1...7))
    func planAndWorkoutUseTheSameCalendarWeekForEveryFirstWeekday(_ firstWeekday: Int) async throws {
        let calendar = calendar(firstWeekday: firstWeekday)
        let weekInterval = try #require(calendar.dateInterval(of: .weekOfYear, for: pivot.startDate(in: calendar)))
        let weekStartDate = weekInterval.start
        let weekStart = CalendarDay(weekStartDate, calendar: calendar)
        let sessionDays = [weekStart.adding(days: 1, calendar: calendar), weekStart.adding(days: 3, calendar: calendar)]
        let blockStart = CalendarDay(year: 2027, month: 1, day: 6)
        let block = TrainingBlock(
            focus: .strength, start: blockStart, plannedWeeks: 4, isDeclared: true, name: "Base",
            routineIDs: [firstRoutine.id, secondRoutine.id], optionalRoutineIDs: [optionalRoutine.id]
        )
        let sessions = sessionDays.enumerated().map { index, day in
            StrengthSession(
                name: index == 0 ? firstRoutine.name : secondRoutine.name,
                startedAt: date(day, calendar: calendar),
                endedAt: date(day, calendar: calendar).addingTimeInterval(3_600),
                routineID: index == 0 ? firstRoutine.id : secondRoutine.id
            )
        }
        let store = TestStore(sessions: sessions, routines: [firstRoutine, secondRoutine, optionalRoutine])
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([
            PlannedStrength(day: weekStart.adding(days: 2, calendar: calendar), routineID: optionalRoutine.id),
        ])
        goal.setRunningSchedule([PlannedRun(
            day: weekStart.adding(days: 4, calendar: calendar), purpose: .easy, isOptional: true
        )])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        for offset in 0..<7 {
            let today = weekStart.adding(days: offset, calendar: calendar)
            let now = date(today, calendar: calendar, hour: 20)
            let done = sessionDays.filter { $0 <= today }.count
            let workout = RoutinesModel(
                routines: store, exercises: store, profiles: store, workouts: store,
                calendar: calendar, clock: { now }
            )
            let plan = PlanModel(
                profiles: store, workouts: store, exercises: store, progression: store, routines: store,
                clock: { now }, calendar: calendar
            )
            await workout.load()
            await plan.load()

            #expect(workout.upNext?.weekProgress == "This week: \(done) of 2 strength sessions")
            #expect(plan.progress?.week?.title == "This week: \(done) of 2 sessions")
            #expect(plan.importedPlanProgress.first?.weeks.allSatisfy { $0.title.hasPrefix("Block week ") } == true)
        }
    }

    @Test func blockWeekDatesKeepTheirOwnIntervalAcrossTheYearBoundary() async throws {
        var calendar = calendar(firstWeekday: 2)
        calendar.locale = Locale(identifier: "en_US")
        let block = TrainingBlock(
            focus: .strength, start: CalendarDay(year: 2026, month: 12, day: 30), plannedWeeks: 2,
            isDeclared: true, name: "Winter", routineIDs: [firstRoutine.id]
        )
        let store = TestStore(routines: [firstRoutine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let now = date(CalendarDay(year: 2027, month: 1, day: 2), calendar: calendar)
        let plan = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar
        )

        await plan.load()

        #expect(plan.importedPlanProgress.first?.weeks.first?.title == blockWeekTitle(
            start: block.start, week: 1, calendar: calendar
        ))
        #expect(plan.importedPlanProgress.first?.weeks.first?.title != "This week")
    }
}
