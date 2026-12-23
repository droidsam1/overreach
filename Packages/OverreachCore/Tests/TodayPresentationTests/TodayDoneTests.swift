import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

@MainActor
@Suite("Today's completed summary")
struct TodayDoneTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!  // swiftlint:disable:this force_unwrapping
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_795_000_000 + 12 * 3_600)
    private let format = Format(locale: Locale(identifier: "en_US"))
    private let press = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }
    private var morning: Date { calendar.startOfDay(for: now).addingTimeInterval(8 * 3_600) }

    private func lift(weight: Double = 80, at start: Date, hasDuration: Bool = true) -> StrengthSession {
        StrengthSession(
            name: "Push A", startedAt: start, endedAt: hasDuration ? start.addingTimeInterval(3_600) : nil,
            entries: [ExerciseEntry(exerciseID: press.id, sets: [WorkoutSet(weightKg: weight, reps: 5, rpe: 8)])],
            source: hasDuration ? .app : .strongImport
        )
    }

    private func model(
        sessions: [StrengthSession] = [], runs: [RunActivity] = [], rest: Bool = false, goal: TrainingGoal? = nil
    ) async throws -> TodayModel {
        let store = TestStore(exercises: [press], sessions: sessions)
        try await store.save(AthleteProfile(goal: goal))
        let source = DoneSource(day: today, runs: runs)
        let model = TodayModel(
            sources: [source], checkIns: rest ? source : nil, profiles: store, workouts: store, exercises: store,
            calendar: calendar, format: format
        )
        await model.load(now: now)
        return model
    }

    @Test func strengthWithARecord() async throws {
        let previous = lift(weight: 70, at: morning.addingTimeInterval(-86_400))
        let model = try await model(sessions: [previous, lift(at: morning)])
        let done = try #require(model.doneToday)
        let session = try #require(done.sessions.first)

        #expect(done.title == "Push A completed")
        #expect(done.activity == .strength)
        #expect(done.sessions.count == 1)
        #expect(session.duration == "60 min")
        #expect(session.sets == 1)
        #expect(session.volume == "400 kg")
        #expect(session.records.contains("Bench Press: Most volume ever in one session: 400 kg (before 350 kg)."))
    }

    @Test func firstLiftHasNoRecordAndUnknownDurationIsOmitted() async throws {
        let model = try await model(sessions: [lift(at: morning, hasDuration: false)])
        let session = try #require(model.doneToday?.sessions.first)

        #expect(session.records.isEmpty)
        #expect(session.duration == nil)
        #expect(session.sets == 1)
    }

    @Test func runningShowsDurationDistanceAndPace() async throws {
        let run = RunActivity(id: "run", source: .appleHealth, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let model = try await model(runs: [run])
        let done = try #require(model.doneToday)
        let session = try #require(done.sessions.first)

        #expect(done.title == "Run completed")
        #expect(done.activity == .run)
        #expect(session.duration == "30 min")
        #expect(session.distance == "5 km")
        #expect(session.pace == "6:00 /km")
        #expect(session.sets == nil)
        #expect(session.volume == nil)
        #expect(session.records.isEmpty)
    }

    @Test func earlyOptionalRunLinksEvenWhenAnotherSourceFails() async throws {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let planned = PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 28, isOptional: true)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: planned)
        let run = RunActivity(id: "watch", source: .garmin, name: "Vigo Running", startedAt: morning,
                              durationSeconds: 2_080, distanceMeters: 4_570)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(
            sources: [DoneSource(day: today, runs: [run]), FailingRunSource()],
            profiles: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        let done = try #require(model.doneToday)

        #expect(done.activity == .run)
        #expect(done.tomorrow.map(\.title) == ["No workout scheduled"])
        let saved = try await store.profile()
        #expect(saved.goal?.scheduledRuns.first?.completion?.matches(run) == true)
    }

    @Test func ambiguousEarlyRunCanBeLinkedFromToday() async throws {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let early = PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 28, isOptional: true)
        let sameDay = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([sameDay, early])
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 2_080, distanceMeters: 4_570)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [DoneSource(day: today, runs: [run])], profiles: store, calendar: calendar)
        await model.load(now: now)
        #expect(model.runLinkSuggestions.count == 2)

        let suggestion = try #require(model.runLinkSuggestions.last)
        #expect(await model.confirmRunLink(suggestion, now: now))
        #expect(model.runLinkSuggestions.isEmpty)
        let saved = try await store.profile()
        let schedule = saved.goal?.scheduledRuns ?? []
        #expect(schedule.first { $0.id == sameDay.id }?.completion == nil)
        #expect(schedule.first { $0.id == early.id }?.completion?.matches(run) == true)
    }

    @Test func ambiguousRunStaysVisibleWhileTodayOffersReviewAndAnotherRunIsPending() async throws {
        let first = PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true)
        let second = PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([first, second])
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(
            sources: [DoneSource(day: today, runs: [run]), FailingRunSource()],
            profiles: store, calendar: calendar, format: format
        )

        await model.load(now: now)

        #expect(model.nextAction == .reviewRun)
        #expect(model.primaryActionTitle() == "Review today's run")
        #expect(model.doneToday?.title == "Run completed")
        #expect(model.doneToday?.sessions.map(\.distance) == ["5 km"])
        #expect(model.runLinkSuggestions.count == 2)
        #expect(model.scheduledRunsToday.map(\.status) == [nil, nil])
        #expect(model.heroTitle == "Review the run before updating your plan.")
        #expect(model.heroReason.contains("A run was recorded."))
        #expect(model.heroReason.contains("leave the entries unchanged."))
        #expect(model.whyHeading == "Review the run before updating your plan.")
        #expect(try await store.profile().goal?.scheduledRuns == [first, second])

        await model.load(now: now)
        #expect(model.nextAction == .reviewRun)
        #expect(model.doneToday?.sessions.count == 1)
        #expect(model.runLinkSuggestions.count == 2)

        let continuation = TodayModel.WorkoutContinuation.resume("Morning session")
        #expect(model.doneToday(continuing: continuation) == nil)
        #expect(model.primaryActionTitle(continuing: continuation) == "Resume workout")
        #expect(model.heroCopy(continuing: continuation).title == "Resume workout")
        #expect(model.heroCopy(continuing: continuation).reason == "Your current workout is still in progress.")
        #expect(model.completedTrainingToday?.sessions.count == 1)

        let link = try #require(model.runLinkSuggestions.first { $0.id.hasPrefix("\(first.id)/") })
        #expect(await model.confirmRunLink(link, now: now))
        #expect(model.doneToday?.sessions.count == 1)
        #expect(model.nextAction == .reviewRun)
        #expect(model.heroTitle == "Review today's planned run.")
        #expect(model.heroReason == "A run remains on today's plan. Open Run details to review it.")
        #expect(model.scheduledRunsToday.count == 2)
        #expect(Set(model.scheduledRunsToday.compactMap(\.status)) == ["Completed"])
        let confirmed = try await store.profile().goal?.scheduledRuns ?? []
        #expect(confirmed.first { $0.id == first.id }?.completion?.matches(run) == true)
        #expect(confirmed.first { $0.id == second.id }?.completion == nil)
    }

    @Test func explicitlyUnlinkedRunRemainsVisibleAfterReload() async throws {
        let planned = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: planned)
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [DoneSource(day: today, runs: [run])], profiles: store, calendar: calendar)
        await model.load(now: now)
        #expect(model.doneToday?.sessions.count == 1)

        goal.setRunningSchedule([planned.skippingAutomaticLink()])
        try await store.save(AthleteProfile(goal: goal))
        await model.load(now: now)

        #expect(model.nextAction == .reviewRun)
        #expect(model.doneToday?.sessions.count == 1)
        #expect(try await store.profile().goal?.scheduledRuns.first?.completion == nil)
    }

    @Test func amberGuidanceStaysVisibleWhileReviewingACompletedRun() async throws {
        let run = RunActivity(id: "run", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let store = TestStore()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([30, 32].map { PlannedRun(day: today, purpose: .easy, durationMinutes: $0) })
        try await store.save(AthleteProfile(goal: goal))
        let source = DoneSource(day: today, runs: [run], sleepHours: 5)
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.readinessLevel == .amber)
        #expect(model.nextAction == .reviewRun)
        #expect(model.completedTrainingToday?.sessions.count == 1)
        #expect(model.heroTitle == model.readinessAdvice)
        #expect(model.heroReason.contains("sleep") || model.heroReason.contains("slept"))
        #expect(model.additionalReviewReason(continuing: nil)?.contains("A run was recorded.") == true)
        #expect(model.heroCopy(continuing: .reviewDraft).reason == model.heroReason)
    }

    @Test func redReadinessKeepsSafetyActionAheadOfCompletedRunSummary() async throws {
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let source = DoneSource(day: today, runs: [run])
        let store = TestStore()
        let model = TodayModel(
            sources: [source], checkIns: source, profiles: store, calendar: calendar, format: format
        )

        await model.load(now: now)

        #expect(model.readinessLevel == .red)
        #expect(model.primaryActionTitle() == "Rest today")
        #expect(model.heroTitle == "Rest today. Ease back into training once you feel well again.")
        #expect(model.heroReason == "Marked as sick in today's check-in. Rest until the symptoms ease.")
        #expect(model.doneToday == nil)
        #expect(model.completedTrainingToday?.sessions.count == 1)
    }

    @Test func loggedRestKeepsTheSickRunAndRestConfirmationVisibleSeparately() async throws {
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let source = DoneSource(day: today, runs: [run])
        let store = TestStore()
        let model = TodayModel(
            sources: [source], checkIns: source, profiles: store, calendar: calendar, format: format
        )

        await model.load(now: now)
        #expect(model.nextAction == .rest)
        #expect(model.doneToday == nil)
        #expect(model.completedTrainingToday?.sessions.count == 1)

        await model.logRest(now: now)

        #expect(model.nextAction == .restLogged)
        #expect(model.doneToday?.title == "Rest logged")
        #expect(model.doneToday?.sessions.isEmpty == true)
        #expect(model.completedTrainingToday?.sessions.count == 1)
    }

    @Test func oldAmbiguousRunDoesNotDescribeTodaysRaceAsRecorded() async throws {
        let yesterday = today.adding(days: -1, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let olderRun = RunActivity(
            id: "old-run", source: .garmin, startedAt: morning.addingTimeInterval(-86_400),
            durationSeconds: 1_800, distanceMeters: 5_000
        )
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([
            PlannedRun(day: today, purpose: .race, durationMinutes: 30),
            PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 30, isOptional: true),
            PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 30, isOptional: true),
        ])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [DoneSource(day: today, runs: [olderRun])], profiles: store, calendar: calendar)

        await model.load(now: now)

        #expect(CalendarDay(olderRun.startedAt, calendar: calendar) == yesterday)
        #expect(model.nextAction == .reviewRun)
        #expect(model.runLinkSuggestions.count == 2)
        #expect(model.completedTrainingToday == nil)
        #expect(model.heroTitle == "Review today's planned run.")
        #expect(model.heroReason == "A run remains on today's plan. Open Run details to review it.")
    }

    @Test func suspendedRefreshCannotStartStrengthWithIncompleteRotationInputs() async throws {
        let routine = Routine(name: "Bench", exerciseIDs: [press.id])
        let store = TestStore(exercises: [press], routines: [routine])
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routine.id)])
        try await store.save(AthleteProfile(goal: goal))
        let source = SuspendedRunSource(day: today, runs: [])
        let model = TodayModel(sources: [source], profiles: store, workouts: store, exercises: store,
                               routines: store, calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.nextAction == .startStrength(routine))
        await source.pauseNextRunRead()
        let refresh = Task { await model.load(now: now) }
        await source.waitUntilPaused()
        #expect(model.nextAction == .loading)
        #expect(model.primaryActionTitle() == nil)
        await source.resume()
        await refresh.value
        #expect(model.nextAction == .startStrength(routine))
    }

    @Test func sameDayRefreshRetainsCompletedRunWhileSourceReadIsSuspended() async throws {
        let run = RunActivity(id: "gated-run", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let source = SuspendedRunSource(day: today, runs: [run])
        let store = TestStore()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule((0..<2).map { _ in
            PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true)
        })
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.completedTrainingToday?.sessions.count == 1)

        await source.pauseNextRunRead()
        let refresh = Task { await model.load(now: now) }
        await source.waitUntilPaused()
        #expect(model.isLoading)
        #expect(model.completedTrainingToday?.sessions.count == 1)
        #expect(model.nextAction == .reviewRun)
        #expect(model.runLinkSuggestions.count == 2)
        #expect(model.heroReason.contains("A run was recorded."))
        await source.resume()
        await refresh.value
        #expect(model.completedTrainingToday?.sessions.count == 1)

        let other = RunActivity(id: "short", source: .garmin, startedAt: morning.addingTimeInterval(3_600),
                                durationSeconds: 300, distanceMeters: 750)
        await source.replaceRuns([run, other])
        await model.load(now: now)
        #expect(model.completedTrainingToday?.sessions.count == 2)
        #expect(model.heroReason.contains("A run was recorded."))

        await source.replaceRuns([])
        await model.load(now: now)
        #expect(model.completedTrainingToday == nil)
        await source.replaceRuns([run])
        await model.load(now: now.addingTimeInterval(86_400))
        #expect(model.completedTrainingToday == nil)
    }

    @Test func staleSuggestionCannotMoveARunOntoNewRest() async throws {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let first = PlannedRun(day: tomorrow, purpose: .easy, durationMinutes: 30)
        let next = PlannedRun(day: tomorrow.adding(days: 1, calendar: calendar), purpose: .easy, durationMinutes: 30)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([first, next])
        let run = RunActivity(id: "watch", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 4_570)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [DoneSource(day: today, runs: [run])], profiles: store, calendar: calendar)
        await model.load(now: now)
        let suggestion = try #require(model.runLinkSuggestions.first)
        goal.setRunningSchedule([PlannedRun(day: today, purpose: .rest), first, next])
        try await store.save(AthleteProfile(goal: goal))
        #expect(!(await model.confirmRunLink(suggestion, now: now)))
        #expect(try await store.profile().goal == goal)
    }

    @Test func ambiguousSourcePairCannotAutomaticallyCompleteAPlanEntry() async throws {
        let planned = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: planned)
        let garmin = RunActivity(
            id: "watch", source: .garmin, startedAt: morning, durationSeconds: 1_800, distanceMeters: 5_000
        )
        let firstCopy = RunActivity(
            id: "health-a", source: .appleHealth, startedAt: morning, durationSeconds: 1_200, distanceMeters: 3_200
        )
        let secondCopy = RunActivity(
            id: "health-b", source: .appleHealth, startedAt: morning.addingTimeInterval(30),
            durationSeconds: 1_200, distanceMeters: 3_200
        )
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(
            sources: [DoneSource(day: today, runs: [garmin, firstCopy, secondCopy])],
            profiles: store, calendar: calendar
        )

        await model.load(now: now)
        let firstSync = try await store.profile()
        #expect(firstSync.goal?.scheduledRuns.first?.completion == nil)
        await model.load(now: now)
        let secondSync = try await store.profile()
        #expect(secondSync.goal?.scheduledRuns.first?.completion == nil)
    }

    @Test func loggedRestShowsTomorrowAndUndoClearsTheSummary() async throws {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let run = PlannedRun(day: tomorrow, purpose: .easy, distanceMeters: 5_000)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        let model = try await model(rest: true, goal: goal)
        #expect(model.doneToday == nil)

        await model.logRest(now: now)
        let done = try #require(model.doneToday)

        #expect(done.title == "Rest logged")
        #expect(done.activity == .rest)
        #expect(done.sessions.isEmpty)
        #expect(done.tomorrow.map(\.title) == ["Easy run"])
        #expect(done.tomorrow.first?.detail == "5 km")
        #expect(model.heroReason == "Marked as sick in today's check-in. Rest until the symptoms ease.")
        await model.undoRest(now: now)
        #expect(model.doneToday == nil)
    }

    @Test func twoSessionsAreListedMostRecentFirst() async throws {
        let run = RunActivity(id: "run", source: .appleHealth, startedAt: morning.addingTimeInterval(3_600),
                              durationSeconds: 1_800, distanceMeters: 0)
        let model = try await model(sessions: [lift(at: morning)], runs: [run])
        let done = try #require(model.doneToday)

        #expect(done.title == "Run completed")
        #expect(done.activity == nil)
        #expect(done.sessions.map(\.title) == ["Run completed", "Push A completed"])
        #expect(done.sessions.first?.distance == nil)
        #expect(done.sessions.first?.pace == nil)
    }
}

private struct FailingRunSource: MetricsSource {
    private enum ReadError: Error { case unavailable }

    let kind = DataSourceKind.appleHealth
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { throw ReadError.unavailable }
}

private actor SuspendedRunSource: MetricsSource {
    nonisolated let kind = DataSourceKind.garmin
    let day: CalendarDay
    private var activities: [RunActivity]
    private var pausesNextRead = false
    private var readStarted = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var resumeWaiter: CheckedContinuation<Void, Never>?

    init(day: CalendarDay, runs: [RunActivity]) {
        self.day = day
        activities = runs
    }

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        guard range.contains(day) else { return [] }
        var metrics = DailyMetrics(day: day, sources: [.garmin])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        if pausesNextRead {
            pausesNextRead = false
            readStarted = true
            startWaiter?.resume()
            startWaiter = nil
            await withCheckedContinuation { resumeWaiter = $0 }
        }
        return activities.filter { start <= $0.startedAt && $0.startedAt < end }
    }

    func pauseNextRunRead() { pausesNextRead = true; readStarted = false }
    func waitUntilPaused() async {
        guard !readStarted else { return }
        await withCheckedContinuation { startWaiter = $0 }
    }
    func resume() { resumeWaiter?.resume(); resumeWaiter = nil }
    func replaceRuns(_ runs: [RunActivity]) { activities = runs }
}

private struct DoneSource: MetricsSource, CheckInRepository {
    let kind = DataSourceKind.appleHealth
    let day: CalendarDay
    let runs: [RunActivity]
    var sleepHours: Double = 8

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [.appleHealth])
        metrics.sleepSeconds = sleepHours * 3_600
        return [metrics]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { runs }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? {
        day == self.day ? CheckIn(day: day, isSick: true) : nil
    }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        range.contains(day) ? [CheckIn(day: day, isSick: true)] : []
    }
    func save(_ checkIn: CheckIn) async throws {}
}
