import Analytics
import Domain
import Testing

@Suite("Substitution dose rules")
struct ExerciseSubstitutionDoseTests {
    @Test func originalLoadCannotBecomeTheSubstitutesStartingLoad() {
        let intent = [PlannedSet(weightKg: 150, reps: 10, targetRPE: 8)]
        let own = [PlannedSet(weightKg: 17.5, reps: 8, targetRPE: 7)]
        let result = ExerciseSubstitution.startingTarget(
            original: intent, own: own, count: 2, comparableHistory: true, bodyweight: false
        )
        #expect(result.sets.map(\.weightKg) == [17.5, 17.5])
        #expect(result.sets.map(\.reps) == [10, 10])
        #expect(result.sets.map(\.targetRPE) == [8, 8])
    }

    @Test func sparseAndBodyweightHistoryRequireCalibrationInsteadOfLoadConversion() {
        let intent = [PlannedSet(weightKg: 150, reps: 10, targetRPE: 9)]
        let own = [PlannedSet(weightKg: 20, reps: 8, targetRPE: 9)]
        let sparse = ExerciseSubstitution.startingTarget(
            original: intent, own: own, count: 2, comparableHistory: false, bodyweight: false
        )
        #expect(sparse.sets.allSatisfy { $0.weightKg == nil && $0.targetRPE == 7 })
        let bodyweight = ExerciseSubstitution.startingTarget(
            original: intent, own: own, count: 2, comparableHistory: true, bodyweight: true
        )
        #expect(bodyweight.sets.allSatisfy { $0.weightKg == nil })
    }
}
