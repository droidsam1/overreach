import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
@Suite("Next-set suggestions without a plain external load")
struct BodyweightAdjustmentTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func offer(
        _ equipment: Equipment, weight: Double?, profile: ExerciseProgressionProfile? = nil, rpe: Double = 10
    ) async throws -> NextSetAdjustment {
        let exercise = Exercise(
            name: "Pull", primaryMuscles: [.lats], equipment: equipment, progressionProfile: profile
        )
        let previous = StrengthSession(
            name: "Pull", startedAt: now.addingTimeInterval(-86_400),
            entries: [ExerciseEntry(exerciseID: exercise.id, sets: (0..<3).map { _ in
                WorkoutSet(weightKg: weight, reps: 8, rpe: 7)
            })]
        )
        let store = TestStore(exercises: [exercise], sessions: [previous])
        let date = now
        let workout = WorkoutModel(
            workouts: store, exercises: store, progression: store, clock: { date }
        )
        await workout.start(Routine(name: "Pull", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(
                exerciseID: exercise.id, scheme: .doubleProgression(sets: 3, minReps: 5, maxReps: 10, targetRPE: 7)
            )
        ]))
        let draft = try #require(workout.exercises.first)
        let first = draft.workingSets[0]
        workout.setEffort(rpe, for: first.id, in: draft.id)
        workout.setDone(true, set: first.id, in: draft.id)
        return try #require(workout.nextSetAdjustment(for: draft.id))
    }

    @Test(arguments: [
        (Equipment.bodyweight, nil as Double?), (.bodyweight, 0), (.band, 15), (.machine, 20),
    ])
    func unloadedBandAndAssistedSetsLoseRepsOnly(equipment: Equipment, weight: Double?) async throws {
        let profile: ExerciseProgressionProfile? = equipment == .machine ? .assistedBodyweight : nil
        let offer = try await offer(equipment, weight: weight, profile: profile)
        let base = offer.base
        #expect(offer.replacement?.reps == base.reps - 2)
        #expect(offer.replacement?.weightKg == base.weightKg)
    }

    @Test func addedWeightOnABodyweightExerciseIsAdjusted() async throws {
        let offer = try await offer(.bodyweight, weight: 15)
        #expect(offer.replacement != nil)
        #expect((offer.replacement?.weightKg ?? 0) <= 15)
        #expect(offer.canApply)
    }
}
