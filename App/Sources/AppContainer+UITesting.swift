import Domain
import Foundation
import Persistence

extension AppContainer {
    /// Launch argument the UI tests (`App/UITests`) pass to get `uiTesting()`.
    static let uiTestingArgument = "-ui-testing"

    static let uiTestingSuite = "overreach.ui-testing"

    static let visualBaselineReply = """
    {"format":"overreach.plan","version":2,"routines":[
      {"id":"baseline-upper","name":"Baseline upper","focus":"strength",
       "exercises":["Bench Press (Barbell)","Bent Over Row (Barbell)"]}
    ]}
    """

    static var isUITesting: Bool { CommandLine.arguments.contains(uiTestingArgument) }

    static var testsPlanFiles: Bool {
        isUITesting && CommandLine.arguments.contains("-ui-testing-plan-files")
    }

    /// Deterministic wiring for UI tests: the built-in exercises in memory, no Health, Garmin or weather, and the
    /// setup and release notes already seen, so a test starts on Today and nothing is saved on the device.
    static func uiTesting() -> AppContainer {
        let suite = uiTestingSuite
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        UserDefaults.standard.removeObject(forKey: "history.layout")
        let status = DefaultsOnboardingStatus(suiteName: suite)
        if !CommandLine.arguments.contains("-ui-testing-onboarding") { status.markOnboardingCompleted() }
        if !CommandLine.arguments.contains("-ui-testing-whats-new") {
            status.markReleaseNotesSeen(version: appVersion ?? "")
        }
        let exercises = if CommandLine.arguments.contains("-ui-testing-technique") {
            ExerciseCatalog.builtIn.filter { ["Bench Press (Barbell)", "Bicep Curl (Dumbbell)"].contains($0.name) }
        } else {
            ExerciseCatalog.builtIn
        }
        var profile = AthleteProfile()
        var routines: [Routine] = []
        if CommandLine.arguments.contains("-ui-testing-plan"),
           let squat = exercises.first(where: { $0.name == "Squat (Barbell)" }) {
            let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
            routines = [routine]
            profile.declaredBlocks = [
                TrainingBlock(
                    focus: .strength, start: CalendarDay(Date()), plannedWeeks: 6,
                    isDeclared: true, routineIDs: [routine.id]
                ),
            ]
            let run = PlannedRun(day: CalendarDay(Date()).adding(days: 3), purpose: .easy)
            profile.goal = TrainingGoal(
                kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run
            )
        }
        let ambiguousTodayRun = CommandLine.arguments.contains("-ui-testing-today-ambiguous-run")
        let ambiguousTodaySource = ambiguousTodayRun ? AmbiguousTodayRunSource() : nil
        if ambiguousTodayRun {
            let today = ambiguousTodaySource?.today ?? CalendarDay(Date())
            var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
            goal.setRunningSchedule([
                PlannedRun(day: today, purpose: .easy, distanceMeters: 5_000, isOptional: true),
                PlannedRun(day: today, purpose: .easy, distanceMeters: 5_200, isOptional: true),
                PlannedRun(day: today, purpose: .long, durationMinutes: 45),
            ])
            profile.goal = goal
        }
        if CommandLine.arguments.contains("-ui-testing-periods"),
           let squat = exercises.first(where: { $0.name == "Squat (Barbell)" }) {
            let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
            routines = [routine]
            let calendar = Calendar.current
            let today = CalendarDay(Date(), calendar: calendar)
            // Yesterday belongs to exactly one of the two periods, including on the first weekday.
            let firstDay = calendar.component(.weekday, from: Date()) == calendar.firstWeekday
            let blockStart = today.adding(days: firstDay ? -15 : -14, calendar: calendar)
            profile.declaredBlocks = [TrainingBlock(
                focus: .strength, start: blockStart, plannedWeeks: 4, isDeclared: true, name: "Base",
                routineIDs: [routine.id], sessionsPerWeek: 2, minSessionsPerWeek: 2, maxSessionsPerWeek: 3
            )]
            let optionalRun = PlannedRun(day: today, purpose: .easy, isOptional: true)
            var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
            goal.setRunningSchedule([optionalRun])
            profile.goal = goal
        }
        if CommandLine.arguments.contains("-ui-testing-equipment"),
           let row = exercises.first(where: { $0.name == "Seated Row (Cable)" }) {
            // Pin the prescription so the equipment UI test exercises load adjustment independently of defaults.
            let scheme = ProgressionScheme.doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8)
            routines.append(Routine(
                name: "Cable row session", focus: .hypertrophy, exerciseIDs: [row.id],
                prescriptions: [RoutinePrescription(exerciseID: row.id, scheme: scheme)]
            ))
        }
        let baseline = CommandLine.arguments.contains("-ui-testing-baseline")
        var sessions: [StrengthSession] = []
        if baseline, let bench = exercises.first(where: { $0.name == "Bench Press (Barbell)" }) {
            let start = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86_400 + 36_000)
            sessions = [StrengthSession(
                name: "Baseline strength", startedAt: start, endedAt: start.addingTimeInterval(1_800),
                entries: [ExerciseEntry(exerciseID: bench.id, sets: [WorkoutSet(weightKg: 50, reps: 8, rpe: 7)])]
            )]
        }
        if CommandLine.arguments.contains("-ui-testing-periods"), let routine = routines.first {
            let yesterday = CalendarDay(Date()).adding(days: -1, calendar: .current)
            let began = yesterday.startDate(in: .current).addingTimeInterval(43_200)
            let ended = began.addingTimeInterval(1_800)
            sessions = [StrengthSession(
                name: routine.name, startedAt: began, endedAt: ended, routineID: routine.id
            )]
        }
        let metricsSources: [any MetricsSource] = if let ambiguousTodaySource {
            [ambiguousTodaySource]
        } else if baseline {
            [VisualBaselineSource()]
        } else {
            []
        }
        let store = uiTestingStore(exercises: exercises, sessions: sessions, profile: profile, routines: routines)
        let container = AppContainer(
            workouts: store, exercises: store, checkIns: store, progression: store, profiles: store,
            routines: store, cycleLogs: store, backupDestination: UITestingSystemServices(),
            restAlerts: UITestingSystemServices(), health: UITestingSystemServices(),
            onboardingStatus: status, metricsSources: metricsSources
        )
        if testsPlanFiles { container.enqueueTestPlans() }
        return container
    }

    private func enqueueTestPlans() {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("empty.overreach")
        try? Data().write(to: empty)
        enqueuePlanDocument(empty)
        for ext in ["overreach", "json"] {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("reply." + ext)
            try? Data(Self.visualBaselineReply.utf8).write(to: url)
            enqueuePlanDocument(url)
        }
    }

    /// The equipment flow needs a loaded target. Seed only Train, so unrelated screens use their usual fixtures.
    static func equipmentUITestWorkouts() -> (any WorkoutRepository)? {
        guard isUITesting, CommandLine.arguments.contains("-ui-testing-equipment"),
              let row = ExerciseCatalog.builtIn.first(where: { $0.name == "Seated Row (Cable)" }) else { return nil }
        let now = Date()
        let sessions = [1.0, 3.0].map { days in
            let start = now.addingTimeInterval(-days * 86_400)
            let sets = (0..<3).map { _ in WorkoutSet(weightKg: 50, reps: 6, rpe: 8) }
            return StrengthSession(
                name: "Pull", startedAt: start, endedAt: start.addingTimeInterval(900),
                entries: [ExerciseEntry(exerciseID: row.id, sets: sets)]
            )
        }
        return InMemoryStore(sessions: sessions)
    }
}

/// A fixed synthetic activity that matches two optional prescriptions, leaving both links for explicit review.
private struct AmbiguousTodayRunSource: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let today: CalendarDay
    let activity: RunActivity

    init() {
        let calendar = Calendar.current
        let now = Date()
        let startOfDay = calendar.startOfDay(for: now)
        let completedAt = max(startOfDay.addingTimeInterval(0.5), now.addingTimeInterval(-1))
        let startedAt = max(startOfDay, completedAt.addingTimeInterval(-1_800))
        let duration = max(0.5, completedAt.timeIntervalSince(startedAt))
        today = CalendarDay(now, calendar: calendar)
        activity = RunActivity(
            id: "ui-today-ambiguous-run", source: .appleHealth, name: "Run",
            startedAt: startedAt, durationSeconds: duration, distanceMeters: 5_000
        )
    }

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        guard range.contains(today) else { return [] }
        var metrics = DailyMetrics(day: today, sources: [.appleHealth])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        start <= activity.startedAt && activity.startedAt < end ? [activity] : []
    }
}

/// Rendering tests must not open permission sheets, query HealthKit or read a previously chosen backup folder.
private struct UITestingSystemServices: HealthWorkoutWriter, RestAlertScheduler, BackupDestination {
    func saveWorkout(for session: StrengthSession) async throws {}
    func deleteWorkout(forSessionID sessionID: UUID) async throws {}
    func scheduleRestEnd(at date: Date, title: String, body: String) async -> DiagnosticOutcome { .succeeded }
    func cancelRestEnd() async {}
    func isConfigured() async -> Bool { false }
    func folderName() async -> String? { nil }
    func configure(folder: URL) async throws {}
    func write(_ data: Data, at date: Date) async throws {}
    func latest() async throws -> Data? { nil }
}

/// Synthetic values only. Relative calendar days keep the real app's current-day queries populated on every run.
private struct VisualBaselineSource: MetricsSource {
    let kind = DataSourceKind.garmin

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if CommandLine.arguments.contains("-ui-testing-source-loading") {
            try await Task.sleep(for: .seconds(60))
        }
        if CommandLine.arguments.contains("-ui-testing-source-failure") { throw BaselineError.unavailable }
        let today = CalendarDay(Date())
        return (0..<90).compactMap { offset in
            let day = today.adding(days: -offset)
            guard range.contains(day) else { return nil }
            var metrics = DailyMetrics(day: day, sources: [.garmin])
            metrics.hrvRMSSDMs = 55 + Double(offset % 7)
            metrics.restingHeartRate = 52 + Double(offset % 3)
            metrics.sleepSeconds = 28_800 - Double(offset % 4) * 600
            metrics.steps = 8_000
            return metrics
        }
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        let midnight = Calendar.current.startOfDay(for: Date())
        return [2, 5].compactMap { offset in
            let date = midnight.addingTimeInterval(-Double(offset) * 86_400 + 36_000)
            guard date >= start, date <= end else { return nil }
            return RunActivity(
                id: "baseline-run-\(offset)", source: .garmin, name: "Baseline easy run",
                startedAt: date, durationSeconds: 1_800, distanceMeters: 5_000, averageHeartRate: 140
            )
        }
    }

    private enum BaselineError: LocalizedError {
        case unavailable
        var errorDescription: String? { "Synthetic recovery source unavailable." }
    }
}
