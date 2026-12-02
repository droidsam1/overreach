import Analytics
import Domain
import Foundation
import Testing

@Suite("Exercise-aware progression")
struct ExerciseProgressionDefaultsTests {
    private func exercise(_ name: String) throws -> Exercise {
        try #require(ExerciseCatalog.builtIn.first { $0.name == name })
    }

    @Test func catalogProfilesCoverEveryBuiltIn() {
        #expect(ExerciseCatalog.builtIn.allSatisfy { ExerciseCatalog.progressionProfile(of: $0.id) != nil })
    }

    @Test func aStrengthSessionUsesDifferentDefaultsForPrimaryAndAccessoryWork() throws {
        let squat = try exercise("Squat (Barbell)")
        let lunge = try exercise("Lunge (Dumbbell)")
        let raise = try exercise("Lateral Raise (Cable)")
        #expect(ProgressionTargets.settings(for: squat, stored: nil, focus: .strength).scheme ==
                .rpeBased(sets: 4, reps: 4, targetRPE: 8))
        #expect(ProgressionTargets.settings(for: lunge, stored: nil, focus: .strength).scheme ==
                .doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8))
        #expect(ProgressionTargets.settings(for: raise, stored: nil, focus: .strength).scheme ==
                .doubleProgression(sets: 3, minReps: 12, maxReps: 20, targetRPE: 8))
    }

    @Test func anIsolationBaselineDoesNotCreateALowRepWave() throws {
        let curl = try exercise("Bicep Curl (Barbell)")
        let settings = ProgressionTargets.settings(for: curl, stored: nil, focus: .strength)
        let baseline = ExerciseExposure(
            date: .distantPast,
            sets: (0..<3).map { _ in WorkoutSet(weightKg: 50, reps: 4, rpe: 8) }
        )
        #expect(FirstProgression.choices(from: baseline, settings: settings, exercise: curl, focus: .strength).isEmpty)
    }

    @Test func aRoutineMayPrescribeItsOwnRoleForAMovement() throws {
        let press = try exercise("Leg Press")
        let scheme = ProgressionScheme.rpeBased(sets: 3, reps: 5, targetRPE: 8)
        let settings = ProgressionTargets.settings(for: press, stored: nil, focus: .strength, prescription: scheme)
        #expect(settings.scheme == scheme)
    }
}
