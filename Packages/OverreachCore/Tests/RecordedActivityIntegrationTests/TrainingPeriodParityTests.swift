import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing
import TodayPresentation
import WorkoutPresentation

private actor ToggleWorkoutRead: WorkoutRepository {
    private struct ReadFailed: Error {}
    private var fails = false
    private let stored: [StrengthSession]

    init(_ stored: [StrengthSession]) { self.stored = stored }
    func setFails(_ value: Bool) { fails = value }
    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] {
        guard !fails else { throw ReadFailed() }
        return stored.filter { $0.startedAt >= start && $0.startedAt <= end }
    }
    func save(_ session: StrengthSession) async throws { throw ReadFailed() }
    func deleteSession(id: UUID) async throws { throw ReadFailed() }
}

private struct WeeklyRunMetrics: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let activities: [RunActivity]
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { $0.startedAt >= start && $0.startedAt < end }
    }
}

@MainActor
@Suite("Training period parity across Today, Plan and Workout")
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
            let todayModel = TodayModel(
                sources: [], profiles: store, workouts: store, routines: store,
                calendar: calendar, format: Format()
            )
            await workout.load()
            await plan.load()
            await todayModel.load(now: now)

            #expect(workout.upNext?.weekProgress == "This week: \(done) of 2 strength sessions")
            #expect(plan.progress?.week?.title == "This week: \(done) of 2 sessions"
                && todayModel.yourWeek?.summary == "\(done) of 2 sessions")
        }
    }

    @Test func blockMaximumDoesNotHideTheNewCalendarWeek() async throws {
        let calendar = calendar(firstWeekday: 2)
        let start = CalendarDay(year: 2027, month: 1, day: 13)
        let block = TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 4, isDeclared: true,
            routineIDs: [firstRoutine.id], sessionsPerWeek: 2, minSessionsPerWeek: 2, maxSessionsPerWeek: 2
        )
        let sessions = [0, 2].map { offset in
            let began = date(start.adding(days: offset, calendar: calendar), calendar: calendar)
            return StrengthSession(name: firstRoutine.name, startedAt: began,
                                   endedAt: began.addingTimeInterval(3600), routineID: firstRoutine.id)
        }
        let now = date(start.adding(days: 5, calendar: calendar), calendar: calendar)
        let store = TestStore(sessions: sessions, routines: [firstRoutine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let workout = RoutinesModel(routines: store, exercises: store, profiles: store, workouts: store,
                                    calendar: calendar, clock: { now })
        let plan = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                             routines: store, clock: { now }, calendar: calendar)
        await workout.load()
        await plan.load()
        #expect(workout.upNext == nil)
        #expect(workout.calendarStrengthProgress == "This week: 0 of 2 strength sessions")
        #expect(plan.progress?.week?.title == "This week: 0 of 2 sessions")
    }

    @Test func exactBlockFixtureKeepsTheCalendarAndBlockWeeksDistinct() async throws {
        let calendar = calendar(firstWeekday: 2)
        let blockStart = CalendarDay(year: 2027, month: 1, day: 6)
        let block = TrainingBlock(
            focus: .strength, start: blockStart, plannedWeeks: 4, isDeclared: true, name: "Base",
            routineIDs: [firstRoutine.id], sessionsPerWeek: 3, minSessionsPerWeek: 2, maxSessionsPerWeek: 3
        )
        let sessions = [0, 2, 5, 7, 10, 13].map { offset in
            let day = blockStart.adding(days: offset, calendar: calendar)
            return StrengthSession(
                name: firstRoutine.name, startedAt: date(day, calendar: calendar),
                endedAt: date(day, calendar: calendar).addingTimeInterval(3_600), routineID: firstRoutine.id
            )
        }
        let store = TestStore(sessions: sessions, routines: [firstRoutine])
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([PlannedRun(
            day: CalendarDay(year: 2027, month: 1, day: 20), purpose: .easy, isOptional: true
        )])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let now = date(CalendarDay(year: 2027, month: 1, day: 20), calendar: calendar)
        let workout = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store,
            calendar: calendar, clock: { now }
        )
        let plan = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar
        )
        let today = TodayModel(sources: [], profiles: store, workouts: store, routines: store, calendar: calendar)
        await workout.load()
        await plan.load()
        await today.load(now: now)

        #expect(plan.importedPlanProgress.first?.weeks.map(\.summary) == [
            "0 completed / 2 planned", "3 completed / 2 planned", "3 completed / 2 planned",
        ])
        #expect(plan.progress?.week?.title == "This week: 1 of 2 sessions")
        #expect(workout.upNext?.weekProgress == "This week: 1 of 2 strength sessions")
        #expect(today.yourWeek?.summary == "1 of 2 sessions")
    }

    @Test func coldFailureKeepsTheBlockAndRunScopeWithoutMarkingStrengthMissed() async throws {
        let calendar = calendar(firstWeekday: 2)
        let now = date(pivot, calendar: calendar)
        let yesterday = pivot.adding(days: -1, calendar: calendar)
        let block = TrainingBlock(focus: .strength, start: yesterday, plannedWeeks: 2, isDeclared: true,
                                  routineIDs: [firstRoutine.id], sessionsPerWeek: 2)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([PlannedStrength(day: yesterday, routineID: firstRoutine.id)])
        goal.setRunningSchedule([PlannedRun(day: pivot, purpose: .easy, durationMinutes: 30)])
        let store = TestStore(routines: [firstRoutine])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let workouts = ToggleWorkoutRead([])
        await workouts.setFails(true)
        let plan = PlanModel(profiles: store, workouts: workouts, exercises: store, progression: store,
                             routines: store, clock: { now }, calendar: calendar)
        let today = TodayModel(sources: [], profiles: store, workouts: workouts, routines: store, calendar: calendar)
        await plan.load()
        await today.load(now: now)
        #expect(plan.progress?.block != nil)
        #expect(plan.weekDays.first { $0.id == yesterday }?.state == .plannedStrength)
        #expect(today.yourWeek?.days.first { $0.id == yesterday }?.state == .plannedStrength)
        let line = try #require(plan.progress?.week)
        #expect(line.title == "Strength history unavailable · 0 of 1 runs")
        #expect(line.accessibilityLabel == line.title)
        #expect(today.yourWeek?.summary == line.title)
    }

    private func recordedRun(on day: CalendarDay, calendar: Calendar) -> RunActivity {
        RunActivity(
            id: "independent-week-run", source: .appleHealth, name: "Easy run",
            startedAt: date(day, calendar: calendar, hour: 10), durationSeconds: 1_800, distanceMeters: 4_000
        )
    }

    private func verifyMissingStrength(_ plan: PlanModel, _ workout: RoutinesModel, _ today: TodayModel) {
        #expect(plan.progress?.week?.title == "Strength history unavailable")
        #expect(plan.progress?.week?.fraction == nil)
        #expect(!plan.blockSummary.hasBar)
        #expect(plan.progress?.block != nil)
        #expect(plan.importedPlanProgress.first?.summary == "Strength history unavailable")
        #expect(workout.calendarStrengthProgress == "Strength history unavailable")
        #expect(workout.upNext == nil)
        #expect(workout.planChecks.isEmpty)
        #expect(today.yourWeek?.summary == "Strength history unavailable")
    }

    @Test func failedStrengthReadDoesNotBecomeZeroAndRecoveryRestoresCounts() async throws {
        let calendar = calendar(firstWeekday: 2)
        let start = CalendarDay(year: 2027, month: 1, day: 6)
        let routine = firstRoutine
        let block = TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 4, isDeclared: true,
            routineIDs: [routine.id], sessionsPerWeek: 2
        )
        let day = CalendarDay(year: 2027, month: 1, day: 19)
        let session = StrengthSession(
            name: routine.name, startedAt: date(day, calendar: calendar),
            endedAt: date(day, calendar: calendar).addingTimeInterval(3_600), routineID: routine.id
        )
        let run = recordedRun(on: day, calendar: calendar)
        let runSource = WeeklyRunMetrics(activities: [run])
        let workouts = ToggleWorkoutRead([session])
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let now = date(CalendarDay(year: 2027, month: 1, day: 20), calendar: calendar)
        let plan = PlanModel(
            profiles: store, workouts: workouts, exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar, runSources: [runSource]
        )
        let workout = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: workouts,
            calendar: calendar, clock: { now }
        )
        let today = TodayModel(
            sources: [runSource], profiles: store, workouts: workouts, routines: store, calendar: calendar
        )

        for failed in [false, true, false] {
            await workouts.setFails(failed)
            await plan.load()
            await workout.load()
            await today.load(now: now)
            let expected: WeekDayState = failed ? .runDone : .bothDone
            #expect(plan.weekDays.first { $0.id == day }?.state == expected)
            #expect(plan.completedTrainingCalendarRows.contains { $0.reference == .run(run) })
            #expect(today.yourWeek?.days.first { $0.id == day }?.state == expected)
            if failed {
                verifyMissingStrength(plan, workout, today)
            } else {
                #expect(plan.progress?.week?.title == "This week: 1 of 2 sessions")
                #expect(workout.upNext?.weekProgress == "This week: 1 of 2 strength sessions")
                #expect(today.yourWeek?.summary == "1 of 2 sessions")
            }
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
