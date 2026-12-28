import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing

private struct CalendarRunSource: MetricsSource {
    private enum ReadError: Error { case unavailable }

    let run: RunActivity
    var fails = false
    var kind: DataSourceKind { fails ? .appleHealth : run.source }
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        if fails { throw ReadError.unavailable }
        return (start...end).contains(run.startedAt) ? [run] : []
    }
}

@MainActor
@Suite("PlanModel")
struct PlanModelTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell, aliases: ["sentadilla"])
    private let bench = Exercise(name: "Bench Press (Barbell)", primaryMuscles: [.chest], equipment: .barbell)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func sessions() -> [StrengthSession] {
        (1...8).map { index in
            StrengthSession(
                name: "Lower",
                startedAt: now.addingTimeInterval(-Double(index) * 3 * 86_400),
                entries: [ExerciseEntry(exerciseID: squat.id, sets: (1...3).map { _ in WorkoutSet(weightKg: 80, reps: 10, rpe: 8) })]
            )
        }
    }

    private func model(history: [StrengthSession] = [], runSources: [any MetricsSource] = []) async -> (PlanModel, TestStore) {
        let store = TestStore(exercises: [squat, bench], sessions: history)
        let fixedNow = now
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar, runSources: runSources
        )
        await model.load()
        return (model, store)
    }

    @Test func balanceDismissalSurvivesReloadAndSpecializationIsSaved() async throws {
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let store = TestStore(exercises: [squat], routines: [routine])
        let fixedNow = now
        var profile = AthleteProfile()
        profile.declaredBlocks = [
            TrainingBlock(
                focus: .strength, start: CalendarDay(now, calendar: calendar), plannedWeeks: 6,
                isDeclared: true, routineIDs: [routine.id]
            ),
        ]
        try await store.save(profile)
        var scopes: [String: Set<String>] = [:]
        let dismissals = MuscleBalanceDismissals(
            read: { scopes[$0, default: []] }, save: { scopes[$0] = $1 }
        )
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar, balanceDismissals: dismissals
        )
        await model.load()
        let id = try #require(model.muscleBalanceRows.first?.id)
        #expect(Set(model.muscleBalanceRows.map(\.id)) == [
            "missingPullPattern-horizontalPull", "missingPullPattern-verticalPull", "emptyRegion-upper",
            "lowVolume-quadriceps",
        ])
        model.dismissMuscleBalance(id)
        await model.load()
        #expect(!model.muscleBalanceRows.contains { $0.id == id })
        #expect(scopes.values.contains { $0.contains(id) })

        await model.toggleSpecialization(.quadriceps)
        #expect(model.specializedMuscles == [.quadriceps])
        #expect(try await store.profile().declaredBlocks.first?.specializedMuscles == [.quadriceps])
    }

    @Test func goalKindAndPriorityLifts() async throws {
        let (model, store) = await model()
        #expect(model.goalKind == .general)
        #expect(!model.showsPriorityLifts)
        #expect(model.goalOptions.map(\.value) == TrainingGoal.Kind.allCases)

        await model.setGoal(kind: .strength)
        #expect(model.showsPriorityLifts)
        #expect(try await store.profile().goal?.kind == .strength)

        model.priorityLiftSearch = "SENTADILLA"
        #expect(model.priorityLiftRows.map(\.name) == ["Squat (Barbell)"])
        await model.togglePriorityLift(squat.id)
        #expect(model.priorityLiftCount == 1)
        #expect(model.priorityLiftRows.first?.isSelected == true)
    }

    @Test func skillGoalsAppearOnPlanEvenWhenNoSetsHaveBeenLogged() async throws {
        let routine = Routine(name: "Hang practice", exerciseIDs: [bench.id], kind: .skill,
                              skillGoal: SkillGoal(measure: .reps, exerciseID: bench.id, target: 8))
        let store = TestStore(exercises: [bench], routines: [routine])
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { fixedNow }, calendar: calendar)
        await model.load()

        #expect(model.skillGoalRows.map(\.title) == ["Hang practice"])
        #expect(model.skillGoalRows.first?.goal == "Repetition target: 8")
        #expect(model.skillGoalRows.first?.progress.contains("Unknown") == true)
    }

    @Test func targetDateToggleKeepsTheChosenDate() async throws {
        let (model, store) = await model()
        #expect(!model.hasTargetDate)
        let chosen = now.addingTimeInterval(70 * 86_400)

        await model.setTargetDate(chosen)
        #expect(model.hasTargetDate)
        #expect(try await store.profile().goal?.targetDate == CalendarDay(chosen, calendar: calendar))

        await model.setHasTargetDate(false)
        #expect(!model.hasTargetDate)
        #expect(try await store.profile().goal?.targetDate == nil)

        await model.setHasTargetDate(true)
        #expect(try await store.profile().goal?.targetDate == CalendarDay(chosen, calendar: calendar))
    }

    @Test func runningOrStrengthPriorityIsOnlyOfferedToHybridGoalsAndPersists() async throws {
        let (model, store) = await model()
        #expect(!model.showsDisciplinePriority)
        await model.setGoal(kind: .hybrid)
        #expect(model.showsDisciplinePriority)
        #expect(model.disciplinePriority == .balanced)

        await model.setPriority(.running)
        #expect(model.disciplinePriority == .running)
        #expect(try await store.profile().goal?.priority == .running)

        await model.setPriority(.balanced)
        #expect(try await store.profile().goal?.priority == nil)
    }

    @Test func aGoalSavedBeforePriorityExistedDecodesAsBalanced() throws {
        let old = #"{"kind":"hybrid","priorityLifts":[]}"#
        let goal = try JSONDecoder().decode(TrainingGoal.self, from: Data(old.utf8))
        #expect(goal.priority == nil)
        #expect(goal.effectivePriority == .balanced)
        let saved = TrainingGoal(kind: .hybrid, priority: .strength)
        let decoded = try JSONDecoder().decode(TrainingGoal.self, from: JSONEncoder().encode(saved))
        #expect(decoded.priority == .strength)
    }

    @Test func aHybridRunningGoalAndDatedSessionSurviveBackupAndReload() async throws {
        let (model, store) = await model()
        #expect(!model.showsRunningPlan)
        await model.setGoal(kind: .hybrid)
        #expect(model.showsRunningPlan)

        model.runningDraft.enabled = true
        model.runningDraft.aimsForPainFree = true
        model.runningDraft.hasTargetTime = true
        model.runningDraft.targetMinutes = 15
        #expect(model.runningGoalPace == "Goal pace 3:00 per km")
        #expect(await model.saveRunningPlan())
        var entry = model.editRunningEntry()
        entry.purpose = .intervals
        entry.minutes = 35
        entry.distanceKm = 5.25
        #expect(await model.saveRunningEntry(entry))

        let profile = try await store.profile()
        let backup = BackupDocument(createdAt: now, profile: profile)
        #expect(try BackupCodec.decode(BackupCodec.encode(backup)).profile == profile)
        await model.load()
        #expect(model.runningGoalSummary == "Run 5 km in 15:00 without pain")
        #expect(model.upcomingRunningEntries.first?.entry.purpose == .intervals)
        #expect(model.upcomingRunningEntries.first?.entry.durationMinutes == 35)
        #expect(model.upcomingRunningEntries.first?.entry.distanceMeters == 5_250)
    }

    @Test func movesTheLegacyDayWithStableIdentityAndAllowsSeveralWorkouts() async throws {
        let (model, store) = await model()
        let old = """
            {"kind":"hybrid","priorityLifts":[],"running":{"distanceMeters":5000,"aimsForPainFree":false},
            "nextRun":{"day":{"year":2026,"month":11,"day":20},"purpose":"intervals","durationMinutes":35}}
            """
        let goal = try JSONDecoder().decode(TrainingGoal.self, from: Data(old.utf8))
        #expect(goal.scheduledStrength.isEmpty)
        let original = try #require(goal.scheduledRuns.first)
        #expect(try JSONDecoder().decode(TrainingGoal.self, from: Data(old.utf8)).scheduledRuns.first?.id == original.id)
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        var moved = model.editRunningEntry(original)
        moved.date = now.addingTimeInterval(4 * 86_400)
        #expect(await model.saveRunningEntry(moved))
        var second = model.editRunningEntry()
        second.date = moved.date
        #expect(await model.saveRunningEntry(second))

        let updated = try #require(try await store.profile().goal)
        #expect(updated.nextRun == nil)
        #expect(updated.scheduledRuns.map(\.id) == [original.id, second.id])
        #expect(updated.scheduledRuns.map(\.day) == Array(repeating: CalendarDay(moved.date, calendar: calendar), count: 2))

        var rest = model.editRunningEntry()
        rest.date = moved.date
        rest.purpose = .rest
        #expect(!(await model.saveRunningEntry(rest)))
        #expect(model.errorMessage == "A running rest day must be the only entry on that date.")
    }

    @Test func movesAnIntactRunOnlyAfterReviewAndRejectsANearbyRace() async throws {
        let (model, store) = await model()
        let today = CalendarDay(now, calendar: calendar)
        let original = PlannedRun(
            day: today, purpose: .intervals, durationMinutes: 40, distanceMeters: 8_000,
            prescription: .init(repetitions: 6, recoverySeconds: 90, intensityBasis: .pace, intensityTarget: 300)
        )
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: original)
        try await store.save(AthleteProfile(goal: goal))
        await model.load()

        let destination = today.adding(days: 3, calendar: calendar)
        let draft = model.reviewRunMove(original, to: destination)
        #expect(try await store.profile().goal?.scheduledRuns == [original])
        let race = PlannedRun(day: destination.adding(days: 1, calendar: calendar), purpose: .race)
        goal.setRunningSchedule([original, race])
        try await store.save(AthleteProfile(goal: goal))
        #expect(!(await model.saveRunningEntry(draft)))
        #expect(try await store.profile().goal?.scheduledRuns == [original, race])

        goal.setRunningSchedule([original])
        try await store.save(AthleteProfile(goal: goal))
        #expect(await model.saveRunningEntry(draft))
        let updated = try #require(try await store.profile().goal?.scheduledRuns.first)
        #expect(updated.id == original.id)
        #expect(updated.day == destination)
        #expect(updated.originalDay == today)
        #expect(updated.purpose == original.purpose)
        #expect(updated.durationMinutes == original.durationMinutes)
        #expect(updated.distanceMeters == original.distanceMeters)
        #expect(updated.prescription == original.prescription)
        #expect(updated.completion == nil)
        #expect(!(await model.saveRunningEntry(draft)))
    }

    @Test func preservesARacePrescriptionWhenMovingAndRestoringTheCalendar() async throws {
        let (model, store) = await model()
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        try await store.save(AthleteProfile(goal: goal))
        await model.load()

        var draft = model.editRunningEntry()
        draft.purpose = .race
        draft.racePriority = .primary
        draft.intensityBasis = .pace
        #expect(!draft.canSave)
        draft.intensityTarget = 300
        draft.repetitions = 3
        draft.recoverySeconds = 60
        #expect(await model.saveRunningEntry(draft))

        let original = try #require(model.upcomingRunningEntries.first?.entry)
        var moved = model.editRunningEntry(original)
        moved.date = calendar.date(byAdding: .day, value: 1, to: moved.date) ?? moved.date
        #expect(await model.saveRunningEntry(moved))

        let profile = await store.profile()
        let backup = BackupDocument(createdAt: now, profile: profile)
        let restored = try BackupCodec.decode(BackupCodec.encode(backup))
        let race = try #require(restored.profile.goal?.scheduledRuns.first)
        #expect(race.id == original.id)
        #expect(race.originalDay == original.day)
        #expect(race.isAdjusted)
        #expect(race.racePriority == .primary)
        #expect(race.prescription == .init(repetitions: 3, recoverySeconds: 60,
                                           intensityBasis: .pace, intensityTarget: 300))
        #expect(model.upcomingRunningEntries.first?.status == "Rescheduled")
    }

    @Test func warnsAboutALongRunPastTheSessionCeilingAndOffersToShortenIt() async throws {
        let recent = RunActivity(id: "long", source: .garmin, startedAt: now.addingTimeInterval(-5 * 86_400),
                                 durationSeconds: 3_000, distanceMeters: 10_000)
        let (model, store) = await model(runSources: [CalendarRunSource(run: recent)])
        let today = CalendarDay(now, calendar: calendar)
        let long = PlannedRun(day: today.adding(days: 2, calendar: calendar), purpose: .long, durationMinutes: 80,
                              distanceMeters: 14_000)
        let easy = PlannedRun(day: today.adding(days: 1, calendar: calendar), purpose: .easy, distanceMeters: 6_000)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 21_100))
        goal.setRunningSchedule([easy, long])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()

        #expect(model.upcomingRunningEntries.map(\.ceilingWarning) == [
            nil, "More than 10% over your longest recent run",
        ])
        let notice = try #require(model.sessionCeilingNotice(for: model.editRunningEntry(long)))
        #expect(notice.explanation.text.hasPrefix("14 km is more than 10% over your longest run"))
        #expect(notice.shortenTitle == "Shorten to 11 km")
        #expect(notice.shortened.distanceKm == 11)
        #expect(notice.shortened.minutes == 62)
        #expect(model.sessionCeilingNotice(for: notice.shortened) == nil)

        #expect(await model.saveRunningEntry(notice.shortened))
        #expect(model.upcomingRunningEntries.allSatisfy { $0.ceilingWarning == nil })
    }

    @Test func pickingASundayRunForTuesdayCreditsTheRecordingWeek() async throws {
        var calendar = self.calendar
        calendar.firstWeekday = 2
        let sunday = now.addingTimeInterval(-86_400)
        let day = CalendarDay(sunday, calendar: calendar)
        let run = RunActivity(id: "watch", source: .garmin, startedAt: sunday.addingTimeInterval(-3_600),
                              durationSeconds: 1_500, distanceMeters: 3_500)
        let monday = PlannedRun(day: day.adding(days: 1, calendar: calendar), purpose: .easy, durationMinutes: 25)
        let tuesday = PlannedRun(day: day.adding(days: 2, calendar: calendar), purpose: .easy, durationMinutes: 25)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([monday, tuesday])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { sunday }, calendar: calendar, runSources: [CalendarRunSource(run: run)])
        await model.load()
        var draft = model.editRunningEntry(tuesday)
        let choices = await model.runningCompletionChoices(for: draft)
        draft.completion = try #require(choices.first?.completion)
        #expect(await model.saveRunningEntry(draft))
        let saved = try #require(try await store.profile().goal?.scheduledRuns.last)
        #expect(saved.day == day)
        #expect(saved.originalDay == tuesday.day)
        #expect(saved.completion?.matches(run) == true)
        #expect(model.progress?.week?.title == "This week: 1 of 1 sessions")
    }

    @Test func unresolvedSourceCopiesCannotAdvanceAnEasyRun() async throws {
        let start = now.addingTimeInterval(-3_600)
        let runs = [
            RunActivity(id: "watch", source: .garmin, startedAt: start, durationSeconds: 1_800, distanceMeters: 5_000),
            RunActivity(id: "a", source: .appleHealth, startedAt: start, durationSeconds: 1_200, distanceMeters: 3_200),
            RunActivity(id: "b", source: .appleHealth, startedAt: start.addingTimeInterval(30),
                        durationSeconds: 1_200, distanceMeters: 3_200),
        ]
        let (model, store) = await model(runSources: runs.map { CalendarRunSource(run: $0) })
        let day = CalendarDay(now, calendar: calendar).adding(days: 2, calendar: calendar)
        let entry = PlannedRun(day: day, purpose: .easy, durationMinutes: 30)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: entry)
        try await store.save(AthleteProfile(goal: goal))
        for _ in 0..<2 {
            await model.load()
            #expect(try await store.profile().goal == goal)
        }
    }

    @Test(arguments: [false, true])
    func movingAnAmbiguousRunToTodayLinksItOnSave(returningToOriginalDay: Bool) async throws {
        let day = CalendarDay(now, calendar: calendar)
        let older = PlannedRun(day: day.adding(days: -1, calendar: calendar), purpose: .easy, durationMinutes: 28)
        let target = PlannedRun(day: day.adding(days: 1, calendar: calendar), purpose: .easy, durationMinutes: 22,
                                originalDay: returningToOriginalDay ? day : nil)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([older, target])
        let run = RunActivity(id: "watch", source: .garmin, startedAt: now.addingTimeInterval(-3_600),
                              durationSeconds: 1_502, distanceMeters: 3_495)
        let (model, store) = await model(runSources: [CalendarRunSource(run: run)])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        #expect(model.profile.goal == goal)
        var draft = model.editRunningEntry(target)
        draft.date = now
        #expect(await model.saveRunningEntry(draft))
        #expect(model.profile.goal?.scheduledRuns.last?.completion?.matches(run) == true)
        await model.load()
        #expect(model.profile.goal?.scheduledRuns.last?.completion?.matches(run) == true)
        #expect(model.profile.goal?.scheduledRuns.first == older)
    }

    @Test func optionalRunLinksAcrossDatesAndRespectsUnlink() async throws {
        let day = CalendarDay(now, calendar: calendar)
        let tomorrow = day.adding(days: 1, calendar: calendar)
        let planned = PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 28, isOptional: true)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: planned)
        let run = RunActivity(id: "watch", source: .garmin, startedAt: now.addingTimeInterval(-3_600),
                              durationSeconds: 2_080, distanceMeters: 4_570)
        let sources = [CalendarRunSource(run: run), CalendarRunSource(run: run, fails: true)]
        let (model, store) = await model(runSources: sources)
        try await store.save(AthleteProfile(goal: goal))
        await model.load()

        let row = try #require(model.upcomingRunningEntries.first)
        let saved = try await store.profile()
        #expect(saved.goal?.scheduledRuns.first?.completion?.matches(run) == true)
        #expect(row.entry.day == day)
        #expect(row.entry.originalDay == tomorrow)
        #expect(row.entry.completion?.startedAt == run.startedAt)
        #expect(model.nextSessionRows.isEmpty)

        var edit = model.editRunningEntry(row.entry)
        edit.completion = nil
        #expect(await model.saveRunningEntry(edit))
        await model.load()
        #expect(model.upcomingRunningEntries.first?.entry.completion == nil)
    }

    @Test func rejectsASecondLinkToTheMirroredRun() async throws {
        let start = now.addingTimeInterval(-2 * 86_400)
        let run = RunActivity(id: "watch", source: .garmin, startedAt: start, durationSeconds: 1_200, distanceMeters: 3_000)
        let mirror = RunActivity(id: "health", source: .appleHealth, startedAt: start.addingTimeInterval(30),
                                 durationSeconds: 1_170, distanceMeters: 3_000)
        let (model, store) = await model(runSources: [CalendarRunSource(run: run), CalendarRunSource(run: mirror)])
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        var draft = model.editRunningEntry()
        draft.date = start
        #expect(await model.saveRunningEntry(draft))
        let row = try #require(model.pastRunningEntries.first)
        #expect(row.status == "No recorded run linked")

        var edit = model.editRunningEntry(row.entry)
        let choices = await model.runningCompletionChoices(for: edit)
        #expect(choices.map(\.completion.activityID) == [run.id])
        edit.completion = choices.first?.completion
        #expect(await model.saveRunningEntry(edit))
        #expect(model.pastRunningEntries.first?.status == "Run completed · no strength recorded")

        var second = model.editRunningEntry()
        second.date = start
        #expect(await model.runningCompletionChoices(for: second).isEmpty)
        second.completion = PlannedRunCompletion(mirror)
        #expect(!(await model.saveRunningEntry(second)))
        #expect(model.errorMessage == "That run is already linked to another entry.")
    }

    @Test func movingACreditedLiftBackToTomorrowSurvivesRefresh() async throws {
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let session = StrengthSession(name: routine.name, startedAt: now.addingTimeInterval(-3_600),
                                      endedAt: now.addingTimeInterval(-60), routineID: routine.id)
        let (model, store) = await model(history: [session])
        try await store.save(routine)
        let today = CalendarDay(now, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let planned = PlannedStrength(day: tomorrow, routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([planned])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        let credited = try #require(model.profile.goal?.scheduledStrength.first)
        #expect(credited.day == today)
        var draft = model.editStrengthEntry(credited)
        draft.date = tomorrow.startDate(in: calendar)
        #expect(await model.saveStrengthEntry(draft))
        await model.load()
        #expect(model.profile.goal?.scheduledStrength.first?.day == tomorrow)
    }

    @Test func movingOneOfTwoMatchingLiftsOntoTheCompletedDayKeepsItsDate() async throws {
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let session = StrengthSession(name: routine.name, startedAt: now.addingTimeInterval(-3_600),
                                      endedAt: now.addingTimeInterval(-60), routineID: routine.id)
        let (model, store) = await model(history: [session])
        try await store.save(routine)
        let day = CalendarDay(now, calendar: calendar)
        let first = PlannedStrength(day: day.adding(days: 1, calendar: calendar), routineID: routine.id)
        let second = PlannedStrength(day: day.adding(days: 2, calendar: calendar), routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([first, second])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        #expect(model.profile.goal == goal)
        var draft = model.editStrengthEntry(first)
        draft.date = now
        #expect(await model.saveStrengthEntry(draft))
        let moved = PlannedStrength(id: first.id, day: day, routineID: routine.id, originalDay: first.day)
        #expect(try await store.profile().goal?.scheduledStrength == [moved, second])
    }

    @Test func savingAnEarlyLiftKeepsItsOriginalDate() async throws {
        let (model, store) = await model()
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        try await store.save(routine)
        let day = CalendarDay(now, calendar: calendar)
        let tomorrow = day.adding(days: 1, calendar: calendar)
        let entry = PlannedStrength(day: day, routineID: routine.id, originalDay: tomorrow)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setStrengthSchedule([entry])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()
        #expect(await model.saveStrengthEntry(model.editStrengthEntry(entry)))
        #expect(try await store.profile().goal?.scheduledStrength == [entry])
    }

    @Test func strengthAssignmentsShareTheCalendarAndKeepTheirIdentityWhenMoved() async throws {
        let (model, store) = await model()
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        try await store.save(routine)
        let day = CalendarDay(now, calendar: calendar)
        let block = TrainingBlock(focus: .strength, start: day, isDeclared: true, routineIDs: [routine.id])
        let run = PlannedRun(day: day, purpose: .easy)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load()

        var draft = model.editStrengthEntry()
        #expect(model.strengthRoutineOptions(for: draft).map(\.value) == [routine.id])
        draft.routineID = routine.id
        #expect(await model.saveStrengthEntry(draft))
        #expect(model.upcomingCalendarRows.map(\.id) == [.strength(draft.id), .run(run.id)])

        let rest = model.editStrengthEntry()
        #expect(!(await model.saveStrengthEntry(rest)))
        let profile = await store.profile()
        let backup = BackupDocument(createdAt: now, profile: profile)
        #expect(try BackupCodec.decode(BackupCodec.encode(backup)).profile == profile)

        let entry = try #require(profile.goal?.scheduledStrength.first)
        var moved = model.editStrengthEntry(entry)
        moved.date = now.addingTimeInterval(86_400)
        #expect(await model.saveStrengthEntry(moved))
        #expect(await model.saveStrengthEntry(rest))
        #expect(model.upcomingCalendarRows.map(\.id) == [.strength(rest.id), .run(run.id), .strength(entry.id)])
        #expect(await model.removeStrengthEntry(entry.id))
        #expect(!(await model.saveStrengthEntry(moved)))
        let saved = await store.profile()
        #expect(saved.goal?.scheduledStrength.map(\.id) == [rest.id])
        #expect(saved.goal?.scheduledRuns == [run])
        #expect(saved.declaredBlocks == [block])
    }

    @Test func completedRunOnAStrengthRestDayLeavesTheRotationPending() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let run = RunActivity(
            id: "dog-run", source: .garmin, name: "Dog run", startedAt: now.addingTimeInterval(-3_600),
            durationSeconds: 900, distanceMeters: 2_000
        )
        let history = ["A", "B", "A", "B"].enumerated().map { index, name in
            let start = now.addingTimeInterval(-Double(8 - index * 2) * 86_400)
            return StrengthSession(
                name: name, startedAt: start, endedAt: start.addingTimeInterval(1_800),
                entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 80, reps: 5)])]
            )
        }
        let (model, store) = await model(history: history, runSources: [CalendarRunSource(run: run)])
        await model.setGoal(kind: .hybrid)
        let rest = model.editStrengthEntry()
        #expect(await model.saveStrengthEntry(rest))

        #expect(model.pendingRotationSummary == "Next in your rotation: A")
        #expect(model.upcomingCalendarRows.first?.isRest == true)
        let row = try #require(model.completedTrainingCalendarRows.first)
        #expect(row.title == "Dog run")
        #expect(row.isRun)

        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        let planned = PlannedRun(day: today, purpose: .easy, completion: PlannedRunCompletion(run))
        goal.setRunningSchedule([planned])
        try await store.save(AthleteProfile(goal: goal))
        await model.load()

        #expect(model.completedTrainingCalendarRows.filter(\.isRun).map(\.id) == [row.id])
        #expect(model.upcomingRunningEntries.first?.status == "Run completed · no strength recorded")
    }

    @Test func completedCalendarListsRunsAndStrengthForTheSameWeek() async throws {
        let start = try #require(calendar.dateInterval(of: .weekOfYear, for: now)?.start)
        let previousWeek = start.addingTimeInterval(-3_600)
        let run = RunActivity(
            id: "recent", source: .garmin, name: "Easy run", startedAt: now.addingTimeInterval(-900),
            durationSeconds: 600, distanceMeters: 1_500
        )
        let olderRun = RunActivity(
            id: "older", source: .garmin, startedAt: previousWeek, durationSeconds: 600, distanceMeters: 1_500
        )
        let history = [
            ("Upper", now.addingTimeInterval(-1_800)), ("Lower", now.addingTimeInterval(-2_700)),
            ("Previous week", previousWeek)
        ].map { name, start in
            StrengthSession(name: name, startedAt: start, endedAt: start.addingTimeInterval(600), entries: [])
        }
        let (model, _) = await model(history: history, runSources: [
            CalendarRunSource(run: run), CalendarRunSource(run: olderRun)
        ])

        #expect(model.completedTrainingCalendarRows.map(\.title) == ["Easy run", "Upper", "Lower"])
        #expect(model.weekDays.last(where: { $0.id == CalendarDay(now, calendar: calendar) })?.state == .bothDone)
    }

    @Test func strengthCalendarIsAvailableWithoutARunningGoal() async {
        let (model, _) = await model()
        await model.setGoal(kind: .hybrid)
        #expect(model.showsHybridCalendar)
        #expect(!model.showsRunningCalendar)
        let rest = model.editStrengthEntry()
        #expect(await model.saveStrengthEntry(rest))
    }

    @Test func newBlockIsDeclaredAndClampedToTheAllowedLength() async throws {
        let (model, store) = await model(history: sessions())
        model.newBlockFocus = .strength
        model.newBlockWeeks = 40

        await model.startNewBlock()

        let block = try #require(try await store.profile().declaredBlocks.last)
        #expect(block.focus == .strength)
        #expect(block.plannedWeeks == model.newBlockWeeksRange.upperBound)
        #expect(model.currentBlockTitle == "Strength")
        #expect(model.currentBlockStart != nil)
    }

    @Test func detectedBlockAndPlanRowsAreDescribed() async {
        let (model, _) = await model(history: sessions())
        #expect(model.currentBlockTitle?.hasSuffix("(detected)") == true)
        #expect(model.planRows.map(\.id) == Array(0..<model.planRows.count))
        #expect(model.planRows.allSatisfy { !$0.title.isEmpty && $0.weeks > 0 })
        #expect(model.findingLines.allSatisfy { !$0.text.isEmpty && !$0.evidence.isEmpty })
        if let next = model.next {
            #expect(next.headline.hasPrefix("Optional "))
            #expect(next.continuation?.contains("Continue") == true)
            #expect(next.reasons.contains { $0.text.contains("Elapsed weeks alone") })
            #expect(next.reasons.allSatisfy { !$0.evidence.isEmpty })
        }
    }

    @Test func loadingAdviceKeepsTheChosenBlockAndLabelsTemplateWeeks() async throws {
        let (model, store) = await model(history: sessions())
        model.newBlockFocus = .strength
        model.newBlockWeeks = 12
        await model.startNewBlock()
        let chosen = await store.profile().declaredBlocks
        await model.load()
        #expect(await store.profile().declaredBlocks == chosen)
        #expect(model.next?.continuation == "Continue strength if it is working for you.")
        #expect(model.next?.reasons.contains { $0.text.contains("Your declared block") } == true)
        #expect(model.planRows.contains { $0.title == "Optional low-stress week" })
        #expect(!model.planRows.contains { $0.title == "Deload" })
    }

    @Test(arguments: [true, false])
    func reviewingADeloadPersistsTheAnswer(accepted: Bool) async throws {
        let history = sessions().map { original in
            var session = original
            session.startedAt = original.startedAt.addingTimeInterval(-8 * 86_400)
            session.endedAt = session.startedAt.addingTimeInterval(3_600)
            return session
        }
        let store = TestStore(exercises: [squat], sessions: history)
        try await store.save(AthleteProfile(goal: TrainingGoal(kind: .hybrid), countsBreaksAutomatically: false))
        let fixedNow = now
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, clock: { fixedNow }, calendar: calendar
        )
        await model.load()
        let pending = try #require(model.pendingDeloadRows.first)
        #expect(model.lastDeloadSummary == nil)

        await model.reviewDeload(id: pending.id, accepted: accepted)
        await model.load()

        #expect(model.pendingDeloadRows.isEmpty)
        #expect(model.deloadRows.count == (accepted ? 1 : 0))
        #expect((model.lastDeloadSummary != nil) == accepted)
        #expect(await store.profile().deloadDecisions.first?.accepted == accepted)
    }

    @Test func olderUnansweredPeriodsStayAvailableForManualReview() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let original = try #require(sessions().first)
        let history = [-115, -101, -73, -59, -45, -31, -17, -3].map { offset in
            let start = today.adding(days: offset, calendar: calendar).startDate(in: calendar)
            return StrengthSession(
                name: original.name, startedAt: start, endedAt: start.addingTimeInterval(3_600),
                entries: original.entries
            )
        }
        let (model, store) = await model(history: history)
        try await store.save(AthleteProfile(goal: TrainingGoal(kind: .hybrid), countsBreaksAutomatically: false))
        await model.load()

        let recent = [today.adding(days: -16, calendar: calendar), today.adding(days: -30, calendar: calendar)]
        #expect(model.pendingDeloadRows.map(\.id.start) == recent)
        #expect(model.olderDeloadRows.count == 5)
        #expect(model.lastDeloadSummary == nil)

        let oldest = try #require(model.olderDeloadRows.last)
        await model.reviewDeload(id: oldest.id, accepted: true)
        #expect(model.pendingDeloadRows.map(\.id.start) == recent)
        #expect(model.olderDeloadRows.count == 4)
        #expect(model.deloadRows.map(\.id) == [oldest.id])
    }

    @Test func withoutTrainingThereIsNoCurrentBlock() async {
        let (model, _) = await model()
        #expect(model.currentBlockTitle == nil)
    }
}
