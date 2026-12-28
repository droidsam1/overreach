import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private actor PlanProgressReadFailure: WorkoutRepository {
    private struct ReadFailed: Error {}

    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] { throw ReadFailed() }
    func save(_ session: StrengthSession) async throws { throw ReadFailed() }
    func deleteSession(id: UUID) async throws { throw ReadFailed() }
}

private struct PartialPlanHistory: WorkoutRepository, UnreadableRecordReporting {
    func unreadableRecords() -> UnreadableRecords { UnreadableRecords(sessions: 1) }
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { [] }
    func save(_ session: StrengthSession) {}
    func deleteSession(id: UUID) {}
}

@MainActor
@Suite("Plan overview")
struct PlanOverviewTests {
    private let now = Date(timeIntervalSince1970: 1_790_259_200)  // Thursday, 24 September 2026.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func blockWeekTitle(start: CalendarDay, week: Int) -> String {
        let first = start.adding(days: (week - 1) * 7, calendar: calendar)
        let last = first.adding(days: 6, calendar: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let startText = first.startDate(in: calendar).formatted(style)
        let endText = last.startDate(in: calendar).formatted(style)
        return "Block week \(week) · \(startText)–\(endText)"
    }

    private func model(goal: TrainingGoal? = nil) async throws -> (PlanModel, TestStore) {
        let store = TestStore(exercises: [], sessions: [])
        if let goal { try await store.save(AthleteProfile(goal: goal)) }
        let fixedNow = now
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar
        )
        await model.load()
        return (model, store)
    }

    @Test func theScheduleLeadsWithTheNextThreeDatedEntriesAndSaysWhenThereAreMore() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let runs = (0..<4).map { PlannedRun(day: today.adding(days: $0), purpose: .easy) }
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: runs[0])
        let (model, store) = try await model(goal: goal)
        var profile = await store.profile()
        profile.goal?.setRunningSchedule(runs)
        try await store.save(profile)
        await model.load()

        #expect(model.nextSessionRows.map(\.id) == runs.prefix(3).map { .run($0.id) })
        #expect(model.hasMoreSessions)
    }

    @Test func calendarWeekNavigationFiltersOccurrencesByTheirScheduledDate() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let thisWeekRun = PlannedRun(day: today.adding(days: 1), purpose: .easy)
        let nextWeekRun = PlannedRun(day: today.adding(days: 8), purpose: .long)
        let strength = PlannedStrength(day: today.adding(days: 9), routineID: UUID())
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: thisWeekRun)
        let (model, store) = try await model(goal: goal)
        var profile = await store.profile()
        profile.goal?.setRunningSchedule([thisWeekRun, nextWeekRun])
        profile.goal?.setStrengthSchedule([strength])
        try await store.save(profile)
        await model.load()

        let currentWeek = try #require(calendar.dateInterval(of: .weekOfYear, for: now)?.start)
        let nextWeek = try #require(calendar.date(byAdding: .weekOfYear, value: 1, to: currentWeek))
        #expect(model.calendarRows(inWeekStarting: currentWeek).map(\.id) == [.run(thisWeekRun.id)])
        #expect(
            model.calendarRows(inWeekStarting: nextWeek).map(\.id) == [.run(nextWeekRun.id), .strength(strength.id)]
        )
        #expect(model.isCurrentCalendarWeek(currentWeek))
        #expect(!model.isCurrentCalendarWeek(nextWeek))
        #expect(
            model.calendarWeekDays(inWeekStarting: nextWeek)
                .first { $0.id == nextWeekRun.day }?.state == .plannedRun
        )
        #expect(
            model.calendarWeekDays(inWeekStarting: nextWeek)
                .first { $0.id == strength.day }?.state == .plannedStrength
        )
    }

    @Test func anExplicitRestDayIsNotAnEmptySchedule() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let rest = PlannedRun(day: today, purpose: .rest)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: rest)
        let (model, _) = try await model(goal: goal)

        let rows = model.nextSessionRows
        #expect(rows.count == 1)
        #expect(rows.first?.isRest == true)
        let undated = try await self.model(goal: TrainingGoal(kind: .hybrid))
        #expect(undated.0.nextSessionRows.isEmpty)
    }

    @Test func theGoalSummaryNamesTheGoalAndItsTargetDate() async throws {
        let (model, _) = try await model(goal: TrainingGoal(kind: .strength))
        #expect(model.goalSummary == model.goalOptions.first { $0.value == .strength }?.name)
        await model.setHasTargetDate(true)
        #expect(model.goalSummary.contains(" · "))
    }

    @Test func pendingBlockStrengthStaysOffTheCalendarUntilBooked() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let start = today.adding(days: -3, calendar: calendar)
        let first = Routine(name: "Routine A")
        let second = Routine(name: "Routine B")
        let block = TrainingBlock(focus: .strength, start: start, plannedWeeks: 4, isDeclared: true,
                                  routineIDs: [first.id, second.id], sessionsPerWeek: 2)
        let run = PlannedRun(day: today.adding(days: 3, calendar: calendar), purpose: .easy, isOptional: true)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        let (model, store) = try await model(goal: goal)
        try await store.save(first)
        try await store.save(second)
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let yesterday = today.adding(days: -1, calendar: calendar).startDate(in: calendar)
        try await store.save(StrengthSession(name: first.name, startedAt: yesterday,
                                             endedAt: yesterday.addingTimeInterval(3_600), routineID: first.id))
        await model.load()

        #expect(model.pendingBlockStrength?.title == "Routine B")
        #expect(model.pendingBlockStrength?.week == start...run.day)
        #expect(model.upcomingCalendarRows.map(\.id) == [.run(run.id)])
        #expect(!model.weekDays.contains { $0.state == .plannedStrength })
        guard case let .run(row) = try #require(model.nextSessionRows.first) else {
            Issue.record("Expected the optional run in the dated schedule")
            return
        }
        #expect(row.title.contains("Optional"))
        #expect(row.entry.day == run.day)

        var booking = model.editStrengthEntry()
        booking.routineID = second.id
        let bookedDay = today.adding(days: 1, calendar: calendar)
        booking.date = bookedDay.startDate(in: calendar)
        #expect(await model.saveStrengthEntry(booking))
        #expect(model.pendingBlockStrength == nil)
        #expect(model.upcomingCalendarRows.map(\.id) == [.strength(booking.id), .run(run.id)])
        #expect(model.weekDays.filter { $0.state == .plannedStrength }.map(\.id) == [bookedDay])

        #expect(await model.removeStrengthEntry(booking.id))
        #expect(model.pendingBlockStrength?.title == second.name)
        try await store.save(StrengthSession(name: second.name, startedAt: yesterday.addingTimeInterval(7_200),
                                             endedAt: yesterday.addingTimeInterval(10_800), routineID: second.id))
        await model.load()
        #expect(model.pendingBlockStrength == nil)
        #expect(model.upcomingCalendarRows.map(\.id) == [.run(run.id)])
    }

    @Test func calendarWeekStillShowsUndatedRequiredStrengthAfterTheBlockWeekTargetCloses() async throws {
        let calendarToday = CalendarDay(year: 2026, month: 9, day: 14) // Monday after the Wed–Tue block week.
        let fixedNow = calendarToday.startDate(in: calendar).addingTimeInterval(12 * 60 * 60)
        let first = Routine(name: "Routine A")
        let second = Routine(name: "Routine B")
        let block = TrainingBlock(
            focus: .strength, start: CalendarDay(year: 2026, month: 9, day: 9), plannedWeeks: 4,
            isDeclared: true, routineIDs: [first.id, second.id], sessionsPerWeek: 2
        )
        let run = PlannedRun(day: calendarToday.adding(days: 2, calendar: calendar), purpose: .easy, isOptional: true)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        let futureDay = calendarToday.adding(days: 3, calendar: calendar)
        let futureStrength = PlannedStrength(day: futureDay, routineID: first.id)
        let store = TestStore(exercises: [], routines: [first, second])
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar
        )
        let wed = CalendarDay(year: 2026, month: 9, day: 9).startDate(in: calendar).addingTimeInterval(10 * 60 * 60)
        let fri = CalendarDay(year: 2026, month: 9, day: 11).startDate(in: calendar).addingTimeInterval(10 * 60 * 60)
        try await store.save(StrengthSession(
            name: first.name, startedAt: wed, endedAt: wed.addingTimeInterval(3_600), routineID: first.id
        ))
        try await store.save(StrengthSession(
            name: second.name, startedAt: fri, endedAt: fri.addingTimeInterval(3_600), routineID: second.id
        ))
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load()

        #expect(model.pendingBlockStrength == nil) // The block week already reached its target.
        #expect(model.undatedStrengthRemainingCount == 2) // The calendar week starts a fresh count.
        #expect(model.nextSessionRows.map(\.id) == [.run(run.id)])

        goal.setStrengthSchedule([futureStrength])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load()
        #expect(model.undatedStrengthRemainingCount == nil)
        #expect(model.upcomingCalendarRows.map(\.id) == [.run(run.id), .strength(futureStrength.id)])
    }

    @Test func importedBlockShowsProgressBeforeTheFirstWorkout() async throws {
        let (model, store) = try await model()
        let day = CalendarDay(now, calendar: calendar)
        let block = TrainingBlock(
            focus: .strength, start: day, plannedWeeks: 4, isDeclared: true, name: "Strength phase",
            routineIDs: [UUID(), UUID()]
        )
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        await model.load()

        let row = try #require(model.importedPlanProgress.first)
        #expect(model.hasProgress)
        #expect(row.title.hasPrefix("Strength phase"))
        #expect(row.summary == "Through block week 1: 0 of 2 planned sessions credited")
        #expect(row.weeks.map(\.title) == [blockWeekTitle(start: day, week: 1)])
        #expect(model.progressSummary == row.summary)
    }

    @Test func accumulatedRowsNameElapsedBlockWeeksAndKeepExtraSessionsVisible() async throws {
        let day = CalendarDay(now, calendar: calendar)
        let routine = Routine(name: "Base")
        let start = day.adding(days: -14, calendar: calendar)
        let block = TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 4, isDeclared: true, name: "Base",
            routineIDs: [routine.id], sessionsPerWeek: 2
        )
        let times: [(offset: Int, hour: Int)] = [(0, 7), (0, 10), (1, 7), (7, 7), (14, 7), (14, 10), (14, 13)]
        let sessions = times.map { offset, hour in
            let startedAt = start.adding(days: offset, calendar: calendar).startDate(in: calendar)
                .addingTimeInterval(Double(hour) * 3_600)
            return StrengthSession(
                name: routine.name, startedAt: startedAt, endedAt: startedAt.addingTimeInterval(3_600),
                routineID: routine.id
            )
        }
        let store = TestStore(sessions: sessions, routines: [routine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let fixedNow = day.startDate(in: calendar).addingTimeInterval(20 * 3_600)
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar
        )

        await model.load()

        let row = try #require(model.importedPlanProgress.first)
        #expect(row.summary == "Through block week 3: 5 of 6 planned sessions credited · 2 extra sessions")
        #expect(row.fraction == 5.0 / 6.0)
        #expect(row.weeks.first?.title == blockWeekTitle(start: start, week: 3))
    }

    @Test func partialHistoryDoesNotDrivePlanAnalysis() async {
        let store = TestStore()
        let model = PlanModel(
            profiles: store, workouts: PartialPlanHistory(), exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar
        )
        await model.load()
        #expect(model.errorMessage == "Could not load your plan.")
        #expect(model.weekReplanDetails == nil)
    }

    @Test func failedHistoryKeepsTheBlockPeriodButMarksItsCountsUnavailable() async throws {
        let store = TestStore(routines: [Routine(name: "Base")])
        let routine = try #require(try await store.allRoutines().first)
        let block = TrainingBlock(
            focus: .strength, start: CalendarDay(now, calendar: calendar), plannedWeeks: 4, isDeclared: true,
            routineIDs: [routine.id]
        )
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let model = PlanModel(
            profiles: store, workouts: PlanProgressReadFailure(), exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar
        )

        await model.load()

        let row = try #require(model.importedPlanProgress.first)
        #expect(row.summary == "Strength history unavailable")
        #expect(row.fraction == nil)
        #expect(row.weeks.first?.title == blockWeekTitle(start: block.start, week: 1))
        #expect(row.weeks.first?.summary == "Strength history unavailable")
    }

    @Test func withoutHistoryProgressSaysSoInsteadOfShowingNothing() async throws {
        let (model, _) = try await model()
        #expect(!model.hasProgress)
        #expect(model.progressSummary == "No progress to show yet")
    }
}
