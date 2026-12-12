import Domain
import Foundation
import Persistence

extension AppContainer {
    /// Launch argument the UI tests (`App/UITests`) pass to get `uiTesting()`.
    static let uiTestingArgument = "-ui-testing"

    static let uiTestingSuite = "overreach.ui-testing"

    static var isUITesting: Bool { CommandLine.arguments.contains(uiTestingArgument) }

    /// Deterministic wiring for UI tests: the built-in exercises in memory, no Health, Garmin or weather, and the
    /// setup and release notes already seen, so a test starts on Today and nothing is saved on the device.
    static func uiTesting() -> AppContainer {
        let suite = uiTestingSuite
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let status = DefaultsOnboardingStatus(suiteName: suite)
        status.markOnboardingCompleted()
        status.markReleaseNotesSeen(version: appVersion ?? "")
        let exercises = ExerciseCatalog.builtIn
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
        if CommandLine.arguments.contains("-ui-testing-progress-session"),
           let squat = exercises.first(where: { $0.name == "Squat (Barbell)" }) {
            let session = StrengthSession(
                name: "Progress report fixture", startedAt: Date().addingTimeInterval(-86_400),
                endedAt: Date().addingTimeInterval(-85_200),
                entries: [ExerciseEntry(
                    exerciseID: squat.id,
                    sets: [WorkoutSet(weightKg: 80, reps: 5), WorkoutSet(weightKg: 80, reps: 5)]
                )]
            )
            let store = InMemoryStore(
                sessions: [session], exercises: exercises, profile: profile, routines: routines
            )
            return AppContainer(
                workouts: store, exercises: store, checkIns: store, profiles: store,
                progression: store, routines: store,
                onboardingStatus: status, metricsSources: []
            )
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
        let store = InMemoryStore(exercises: exercises, profile: profile, routines: routines)
        return AppContainer(
            workouts: store, exercises: store, checkIns: store, progression: store, profiles: store,
            routines: store, onboardingStatus: status, metricsSources: []
        )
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
