import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
struct RoutineVariantEdgeTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 1)

    private func setup(_ exercise: Exercise, routine: Routine,
                       override: TrainingBlock.ExerciseOverride) async throws -> (WorkoutModel, TestStore) {
        let store = TestStore(exercises: [exercise], routines: [routine])
        var profile = AthleteProfile()
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 2, isDeclared: true,
            routineIDs: [routine.id], weekAdjustments: [.init(week: 1, routineVariants: [
                .init(routineID: routine.id, reason: .deload, exercises: [override])
            ])])]
        try await store.save(profile)
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                 clock: { day.startDate() })
        return (model, store)
    }

    @Test func powerRepAndEffortOverridesReachLogger() async throws {
        let exercise = Exercise(name: "Box Jump", primaryMuscles: [.quadriceps], progressionProfile: .power)
        let routine = Routine(name: "Power", exerciseIDs: [exercise.id])
        let (model, _) = try await setup(exercise, routine: routine,
            override: .init(exerciseID: exercise.id, workingSets: 2, reps: 2, targetRPE: 6))
        await model.start(routine)
        #expect(model.routinePreview != nil)
        model.startPreviewedRoutine(adapted: true)
        #expect(model.exercises[0].workingSets.map(\.reps) == [2, 2])
        #expect(model.exercises[0].target.sets.map(\.targetRPE) == [6, 6])
    }

    @Test func timedRoutineKeepsDurationWhenExerciseHasStoredSettings() async throws {
        let exercise = Exercise(name: "Plank", primaryMuscles: [.core], progressionProfile: .isometric)
        let routine = Routine(name: "Core", exerciseIDs: [exercise.id],
                              holds: [.init(exerciseID: exercise.id, sets: 3, seconds: 30)])
        let (model, store) = try await setup(exercise, routine: routine,
            override: .init(exerciseID: exercise.id, workingSets: 1))
        try await store.save(ProgressionSettings(incrementKg: 2.5, focus: .strength), for: exercise.id)
        await model.start(routine)
        model.startPreviewedRoutine(adapted: true)
        #expect(model.exercises[0].workingSets.map(\.durationSeconds) == [30])
        #expect(model.exercises[0].workingSets[0].reps == nil)
    }

    @Test func plainPowerRoutineKeepsManualEffortAndThreeRepTargets() async throws {
        let exercise = Exercise(name: "Box Jump", primaryMuscles: [.quadriceps], progressionProfile: .power)
        let store = TestStore(exercises: [exercise])
        let model = WorkoutModel(workouts: store, exercises: store, progression: store)
        await model.start(Routine(name: "Power", exerciseIDs: [exercise.id]))
        #expect(model.exercises[0].workingSets.map(\.reps) == [3, 3, 3])
        #expect(model.exercises[0].target.sets.isEmpty)
        #expect(model.exercises[0].progressionOffer == nil)
    }
}
