import Domain

/// Directional, reviewed matches. Shared tags alone never establish goal equivalence.
public enum ExerciseSubstitution {
    public enum Tier: Int, CaseIterable, Sendable { case keepsGoal, variation, other }
    public struct Assessment: Sendable {
        public let tier: Tier
        public let changesEmphasis: Bool
        public let isReviewedPair: Bool
        public let evidence: EvidenceReference
    }

    public static func assess(
        original: Exercise, substitute: Exercise, confirmedFocus: TrainingFocus?, feasibleDose: Bool
    ) -> Assessment {
        let bench = ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" }
        let pushUp = ExerciseCatalog.builtIn.first { $0.name == "Push Up" }
        let reviewed = original == bench && substitute == pushUp
            && !original.isCustom && !substitute.isCustom
            && original.primaryMuscles == [.chest] && substitute.primaryMuscles == [.chest]
        let related = original.movementPattern != nil && original.movementPattern == substitute.movementPattern
        let preserves = reviewed && confirmedFocus == .hypertrophy && feasibleDose
        return Assessment(
            tier: preserves ? .keepsGoal : (reviewed || related ? .variation : .other),
            changesEmphasis: original.primaryMuscles != substitute.primaryMuscles, isReviewedPair: reviewed,
            evidence: EvidenceReference(key: "exercise-substitution", level: reviewed ? .moderate : .heuristic)
        )
    }
}
