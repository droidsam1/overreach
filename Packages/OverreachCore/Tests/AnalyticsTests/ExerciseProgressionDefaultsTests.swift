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
        let choices = FirstProgression.choices(from: baseline, settings: settings, exercise: curl, focus: .strength)
        #expect(choices.map(\.strategy) == [.repetitions])
        let target = try #require(choices.first?.target)
        #expect(target.sets.map(\.reps) == [8, 8, 8])
        #expect(target.sets.map(\.weightKg) == [45, 45, 45])
        #expect(target.reasons == [.lighterStartForProfile])
    }

    @Test func assistedPullUpsDoNotAddCounterweightAutomatically() throws {
        let pullUp = try exercise("Pull Up (Assisted)")
        let settings = ProgressionTargets.settings(for: pullUp, stored: nil, focus: .strength)
        #expect(settings.incrementKg == 0)
        #expect(settings.scheme == .doubleProgression(sets: 3, minReps: 5, maxReps: 10, targetRPE: 8))
    }

    @Test func customProfilesSurviveBackupAndDriveProgression() throws {
        let custom = Exercise(name: "New calf raise", primaryMuscles: [.calves],
                              isCustom: true, progressionProfile: .isolation)
        let backup = BackupDocument(createdAt: .distantPast, exercises: [custom])
        let restored = try BackupCodec.decode(BackupCodec.encode(backup))
        let exercise = try #require(restored.exercises.first)
        #expect(exercise.progressionProfile == .isolation)
        #expect(ProgressionTargets.settings(for: exercise, stored: nil, focus: .strength).scheme ==
                .doubleProgression(sets: 3, minReps: 8, maxReps: 15, targetRPE: 8))
    }

    @Test func aRoutineMayPrescribeItsOwnRoleForAMovement() throws {
        let press = try exercise("Leg Press")
        let scheme = ProgressionScheme.rpeBased(sets: 3, reps: 5, targetRPE: 8)
        let settings = ProgressionTargets.settings(for: press, stored: nil, focus: .strength, prescription: scheme)
        #expect(settings.scheme == scheme)
    }
}
