import Analytics
import Domain

extension ProgressionReason {
    /// Shared by the logger and the next-exposure summary. On assisted exercises the logged weight is help, so
    /// lowering it makes the set harder; unloaded sets have no weight to lower.
    public func holdExplanation(for exercise: Exercise, target: ExerciseTarget) -> String? {
        switch self {
        case .repeatWithLowRPE:
            L10n.text("Load increase withheld. The logged effort was below the range used for estimates.")
        case .repeatWithoutUsableEstimate:
            L10n.text("Load increase withheld. An estimate needs a loaded set of 12 reps or fewer.")
        case .repeatWithoutComparableSets:
            L10n.text("Load increase withheld. Comparable working sets at the same weight are needed.")
        case .repeatAfterHighEffort, .holdLoadAfterHighEffort:
            if exercise.effectiveProgressionProfile != .assistedBodyweight,
               target.sets.contains(where: { ($0.weightKg ?? 0) > 0 }) {
                L10n.text("Effort was high. Do fewer reps or use less weight if you need more reps in reserve.")
            } else {
                L10n.text("Effort was high. Do fewer reps if you need more reps in reserve.")
            }
        case let .reducedAfterHighEffort(onReducedDay):
            if onReducedDay {
                L10n.text("Effort on a lighter day was well above your usual target, so this target is easier.")
            } else {
                L10n.text("Effort was well above the target, so this target is easier.")
            }
        case .repeatBeforeLargeRepRangeJump:
            L10n.text(
                "The next load is a large jump even at the low end of the range. Repeat or adjust your rep range."
            )
        default:
            nil
        }
    }
}
