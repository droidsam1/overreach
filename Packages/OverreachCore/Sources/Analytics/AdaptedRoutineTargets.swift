import Domain
import Foundation

/// Explicit targets choose the dose; the existing RIR load model chooses the corresponding load.
/// No automatic return ramp is inferred from a vacation or a lighter week.
public enum AdaptedRoutineTargets {
    public static func variant(
        in adjustment: TrainingBlock.WeekAdjustment?, routineID: UUID
    ) -> TrainingBlock.RoutineVariant? {
        adjustment?.routineVariants?.first { $0.routineID == routineID }
    }

    /// Applies overrides to the base target, before day-level safety caps. Callers handle omissions.
    /// Unloaded and assisted exercises retain their load: changing assistance requires a body-mass model.
    public static func applied(
        _ override: TrainingBlock.ExerciseOverride?, to target: ExerciseTarget,
        incrementKg: Double = 0, loadIsAssistance: Bool = false
    ) -> ExerciseTarget {
        guard let override else { return target }
        guard override.omitted != true else { return ExerciseTarget(sets: [], reasons: target.reasons) }
        guard let last = target.sets.last else { return target }
        let count = min(20, max(1, override.workingSets ?? target.sets.count))
        let sets = (0..<count).map { index in
            let original = index < target.sets.count ? target.sets[index] : last
            let reps = min(100, max(1, override.reps ?? original.reps))
            let rpe = min(10, max(5, override.targetRPE ?? original.targetRPE))
            let weight = original.weightKg.map { weight in
                guard !loadIsAssistance, weight > 0,
                      let before = LoadPrescription.fractionOfOneRepMax(reps: original.reps, rpe: original.targetRPE),
                      let after = LoadPrescription.fractionOfOneRepMax(reps: reps, rpe: rpe)
                else { return weight }
                return LoadPrescription.round(weight * after / before, toIncrement: incrementKg)
            }
            return PlannedSet(weightKg: weight, reps: reps, targetRPE: rpe)
        }
        return ExerciseTarget(sets: sets, reasons: target.reasons)
    }
}
