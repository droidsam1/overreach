@testable import AIExchange
import Analytics
import Domain
import Testing

@Suite("Rest in plan duration")
struct RestWorkloadTests {
    @Test func estimatesUseTheSharedRestForKnownAndUnknownExercises() {
        for profile in [nil, .compound, .isolation, .unilateral] as [ExerciseProgressionProfile?] {
            let exercise = Exercise(name: "Custom", primaryMuscles: [.chest], equipment: .machine,
                                    progressionProfile: profile)
            for explicit in [nil, 45] as [Int?] {
                let routine = Routine(name: "Test", focus: .hypertrophy, exerciseIDs: [exercise.id], prescriptions: [
                    RoutinePrescription(exerciseID: exercise.id,
                                        scheme: .doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8),
                                        restSeconds: explicit),
                ])
                let result = PlanWorkload.workload(routine, catalog: [exercise.id: exercise], settings: [:])
                let rest = RestPrescription.resolve(focus: .hypertrophy, profile: profile, explicitRest: explicit)
                let workSeconds = profile == .unilateral ? 180.0 : 90.0
                #expect(result.seconds == workSeconds + Double(rest.seconds * 2))
            }
        }
    }
}
