import PresentationKit

enum AdjustmentPilot {
    static func results(for exercises: [DraftExercise]) -> [String] {
        let sets = exercises.flatMap(\.workingSets)
        return [true, false].compactMap { increase in
            let adjusted = sets.filter { $0.automaticIncrease == increase }
            guard !adjusted.isEmpty else { return nil }
            let overrides = adjusted.filter { set in
                guard let target = set.automaticTarget else { return false }
                return set.effortAdjustedTarget != target || set.hasManualTarget == true
                    || set.weightKg != target.weightKg
            }
            let completed = adjusted.filter { set in
                guard let target = set.automaticTarget else { return false }
                return set.isDone && set.effortAdjustedTarget == target && set.weightKg == target.weightKg
            }
            let rated = completed.filter { set in
                guard set.effortWasEntered == true, let rpe = set.rpe else { return false }
                return (0...10).contains(rpe)
            }
            let withinBand = rated.count { set in
                guard let target = set.automaticTarget, let rpe = set.rpe else { return false }
                return rpe > target.targetRPE - 1 && rpe <= target.targetRPE + 1
            }
            let exhausted = rated.count { $0.rpe == 10 }
            let withReps = completed.filter { $0.reps != nil }
            let short = withReps.count { set in
                guard let target = set.automaticTarget, let reps = set.reps else { return false }
                return reps < target.reps
            }
            let direction = increase ? L10n.text("Increases") : L10n.text("Reductions")
            return L10n.format(
                "{1} · Overridden {2}/{3} · In effort band {4}/{5} · RPE 10 {6}/{5} · Missed reps {7}/{8}",
                direction, String(overrides.count), String(adjusted.count), String(withinBand), String(rated.count),
                String(exhausted), String(short), String(withReps.count)
            )
        }
    }
}
