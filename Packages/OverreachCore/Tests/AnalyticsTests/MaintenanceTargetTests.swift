import Analytics
import Domain
import Foundation
import Testing

struct MaintenanceTargetTests {
    @Test func familiarLoadSetCeilingAndRecoveryCapsCompose() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let scheme = ProgressionScheme.doubleProgression(sets: 4, minReps: 8, maxReps: 12, targetRPE: 8)
        let routine = Routine(name: "Push", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(exerciseID: exercise.id, scheme: scheme),
        ])
        let history = [StrengthSession(name: "Push", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: (0..<4).map { _ in
                WorkoutSet(weightKg: 60, reps: 12, rpe: 8)
            }),
        ])]
        let normal = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                      context: .init(routine: routine))
        let maintained = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
            context: .init(routine: routine, maintenanceSets: 2))
        #expect(normal.target.sets.count == 4)
        #expect(maintained.target.sets.count == 2)
        #expect(maintained.target.sets.allSatisfy { ($0.weightKg ?? 0) <= 60 && $0.targetRPE <= 8 })
        let recovery = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
            context: .init(routine: routine, dose: .reactiveDeload(stressAware: true),
                           maximumRPE: 5, maintenanceSets: 3))
        #expect(recovery.target.sets.count <= 3)
        #expect(recovery.target.sets.allSatisfy { $0.targetRPE <= 5 && ($0.weightKg ?? 0) <= 60 })
    }
}
