import Analytics
import Domain
import Fixtures
import Testing
@testable import WorkoutPresentation

@MainActor
struct VolumeTrialRecoveryTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 1)
    private let lift = Exercise(name: "Bench", primaryMuscles: [.chest])

    @Test func laterDeloadAndLightChoiceTakePrecedence() async throws {
        let routine = Routine(name: "Upper", exerciseIDs: [lift.id], prescriptions: [
            .init(exerciseID: lift.id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 8)),
        ])
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: .volumeExperiment,
                                                    exercises: [.init(exerciseID: lift.id, workingSets: 5)])
        var profile = AthleteProfile()
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [
                                            .init(week: 1, routineVariants: [variant]),
                                        ])]
        profile.deloads = [.init(start: day, days: 7)]
        let store = TestStore(exercises: [lift], routines: [routine])
        try await store.save(profile)
        let now = day.startDate()
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                   routines: store, clock: { now })
        await workout.start(routine, offerLightChoice: true)
        #expect(workout.routinePreview == nil)
        #expect(workout.exercises.first?.target.sets.count == 2)

        profile.deloads = []
        try await store.save(profile)
        let light = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                 routines: store, clock: { now })
        await light.start(routine, offerLightChoice: true)
        #expect(light.routinePreview?.isLightChoice == true)
        light.startPreviewedRoutine(adapted: true)
        #expect(light.exercises.first?.target.sets.count != 5)
    }

    @Test func reducedTrialDoesNotResetProgressionOrAffectOtherLifts() async throws {
        let other = Exercise(name: "Row", primaryMuscles: [.lats])
        let routine = Routine(name: "Upper", exerciseIDs: [lift.id, other.id], prescriptions: [
            .init(exerciseID: lift.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
            .init(exerciseID: other.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
        ])
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: .volumeExperiment, exercises: [
            .init(exerciseID: lift.id, workingSets: 2, expectedWorkingSets: 3),
        ])
        var profile = AthleteProfile()
        let adjustment = TrainingBlock.WeekAdjustment(week: 1, routineVariants: [variant])
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [adjustment])]
        let store = TestStore(exercises: [lift, other], routines: [routine])
        try await store.save(profile)
        let now = day.startDate()
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                   routines: store, clock: { now })
        await workout.start(routine)
        workout.startPreviewedRoutine(adapted: true)
        let drafts = workout.exercises
        #expect(drafts.map { $0.workingSets.count } == [2, 3])
        for exercise in drafts {
            for set in exercise.workingSets { workout.setDone(true, set: set.id, in: exercise.id) }
        }
        #expect(await workout.finish())
        let saved = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.entries.map(\.countsForProgression) == [false, true])
        #expect(saved.entries[0].recordedStrengthTarget?.isVolumeTrialReduction == true)
        #expect(ExerciseExposure.history(of: lift.id, in: [saved]).isEmpty)
        #expect(ExerciseExposure.history(of: other.id, in: [saved]).count == 1)
    }

    @Test func changedPrescriptionIsNotMarkedAsReduced() async throws {
        let routine = Routine(name: "Upper", exerciseIDs: [lift.id], prescriptions: [
            .init(exerciseID: lift.id, scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8)),
        ])
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: .volumeExperiment, exercises: [
            .init(exerciseID: lift.id, workingSets: 2, expectedWorkingSets: 3),
        ])
        var profile = AthleteProfile()
        let adjustment = TrainingBlock.WeekAdjustment(week: 1, routineVariants: [variant])
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [adjustment])]
        let store = TestStore(exercises: [lift], routines: [routine])
        try await store.save(profile)
        let now = day.startDate()
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                   routines: store, clock: { now })
        await workout.start(routine)
        workout.startPreviewedRoutine(adapted: true)
        let exercise = try #require(workout.exercises.first)
        for set in exercise.workingSets { workout.setDone(true, set: set.id, in: exercise.id) }
        #expect(await workout.finish())
        let saved = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.entries.first?.countsForProgression == true)
    }

    @Test func increasedTrialDoesNotBecomeTheNextProgressionBaseline() async throws {
        let routine = Routine(name: "Upper", exerciseIDs: [lift.id], prescriptions: [
            .init(exerciseID: lift.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
        ])
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: .volumeExperiment, exercises: [
            .init(exerciseID: lift.id, workingSets: 4, expectedWorkingSets: 3),
        ])
        var profile = AthleteProfile()
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [
                                            .init(week: 1, routineVariants: [variant]),
                                        ])]
        let store = TestStore(exercises: [lift], routines: [routine])
        try await store.save(profile)
        let now = day.startDate()
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                   routines: store, clock: { now })
        await workout.start(routine)
        workout.startPreviewedRoutine(adapted: true)
        let exercise = try #require(workout.exercises.first)
        #expect(exercise.workingSets.count == 4)
        for set in exercise.workingSets { workout.setDone(true, set: set.id, in: exercise.id) }
        #expect(await workout.finish())
        let saved = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.entries.first?.countsForProgression == false)
        #expect(ExerciseExposure.history(of: lift.id, in: [saved]).isEmpty)
        var loaded = saved
        for index in loaded.entries[0].sets.indices { loaded.entries[0].sets[index].weightKg = 20 }
        if var target = loaded.entries[0].recordedStrengthTarget {
            for index in target.sets.indices { target.sets[index].weightKg = 20 }
            loaded.entries[0].recordedStrengthTarget = target
        }
        let review = SessionReviewer.review(loaded, history: [], exercises: [lift], settings: [:])
        #expect(review.exercises.first?.progressionExclusion == .volumeTrial)
        #expect(review.exercises.first?.outcome == .met)
        var incomplete = loaded
        incomplete.entries[0].sets.removeLast()
        let partial = SessionReviewer.review(incomplete, history: [], exercises: [lift], settings: [:])
        #expect(partial.exercises.first?.outcome == .unfinished)
    }
}
