import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
struct MaintenanceWorkoutTests {
    @Test func savedMaintenanceDoseReachesLoggerAndExpiresWithoutChangingRoutine() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let today = CalendarDay(now)
        let exercise = Exercise(name: "Press", primaryMuscles: [.chest], equipment: .barbell)
        let routine = Routine(name: "Push", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(exerciseID: exercise.id,
                scheme: .linearLoad(sets: 4, reps: 6, targetRPE: 8)),
        ])
        let store = TestStore(exercises: [exercise], routines: [routine])
        var profile = AthleteProfile()
        profile.strengthMaintenance = StrengthMaintenanceIntent(
            start: today, end: today, review: today, priority: .running,
            exerciseIDs: [exercise.id], muscleGroups: [.chest], doses: [
                StrengthMaintenanceDose(routineID: routine.id, exerciseID: exercise.id, originalSets: 4, sets: 2),
            ]
        )
        try await store.save(profile)
        let model = WorkoutModel(workouts: store, exercises: store, progression: store,
                                 profiles: store, clock: { now })
        await model.start(routine)
        #expect(model.exercises.first?.workingSets.count == 2)
        let after = now.addingTimeInterval(86_400)
        let next = WorkoutModel(workouts: store, exercises: store, progression: store,
                                profiles: store, clock: { after })
        await next.start(routine)
        #expect(next.exercises.first?.workingSets.count == 4)
        #expect(try await store.allRoutines() == [routine])
    }
}
