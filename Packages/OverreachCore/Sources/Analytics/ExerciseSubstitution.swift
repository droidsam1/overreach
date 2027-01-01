import Domain

/// Directional, reviewed matches. Shared tags alone never establish goal equivalence.
public enum ExerciseSubstitution {
    public enum Tier: Int, CaseIterable, Sendable { case keepsGoal, variation, other }
    public struct Assessment: Sendable {
        public let tier: Tier
        public let changesEmphasis: Bool
        public let isReviewedPair: Bool
        public let review: Review?
        public let evidence: EvidenceReference
    }

    public enum Review: String, CaseIterable, Sendable {
        case benchPushUp, squatLegPress, rdlDumbbell, cableInclineRow, curlIncline
    }

    private struct Pair {
        let review: Review
        let original: String
        let substitute: String
    }

    private static let pairs: [Pair] = [
        .init(review: .benchPushUp, original: "Bench Press (Barbell)", substitute: "Push Up"),
        .init(review: .squatLegPress, original: "Squat (Barbell)", substitute: "Leg Press"),
        .init(review: .rdlDumbbell, original: "Romanian Deadlift (Barbell)",
              substitute: "Romanian Deadlift (Dumbbell)"),
        .init(review: .cableInclineRow, original: "Seated Row (Cable)", substitute: "Incline Row (Dumbbell)"),
        .init(review: .curlIncline, original: "Bicep Curl (Dumbbell)", substitute: "Incline Curl (Dumbbell)")
    ]

    private static func matches(_ exercise: Exercise, name: String) -> Bool {
        guard !exercise.isCustom, exercise.name == name,
              let builtIn = ExerciseCatalog.builtIn.first(where: { $0.id == exercise.id }) else { return false }
        return builtIn.name == name && exercise.name == builtIn.name
            && exercise.primaryMuscles == builtIn.primaryMuscles
            && exercise.secondaryMuscles == builtIn.secondaryMuscles
            && exercise.equipment == builtIn.equipment && exercise.movementPattern == builtIn.movementPattern
    }

    public static func assess(
        original: Exercise, substitute: Exercise, confirmedFocus: TrainingFocus?, feasibleDose: Bool,
        painRestricted: Bool = false
    ) -> Assessment {
        let review = pairs.first {
            matches(original, name: $0.original) && matches(substitute, name: $0.substitute)
        }?.review
        let reverse = pairs.contains {
            matches(original, name: $0.substitute) && matches(substitute, name: $0.original)
        }
        let related = reverse || (original.movementPattern != nil
            && original.movementPattern == substitute.movementPattern)
        let preserves = review != nil && confirmedFocus == .hypertrophy && feasibleDose && !painRestricted
        return Assessment(
            tier: painRestricted ? .other : (preserves ? .keepsGoal : (review != nil || related ? .variation : .other)),
            changesEmphasis: original.primaryMuscles != substitute.primaryMuscles || review == .curlIncline,
            isReviewedPair: review != nil, review: review,
            evidence: EvidenceReference(
                key: "exercise-substitution", level: review == .benchPushUp ? .moderate : .heuristic
            )
        )
    }

    /// Original loads are deliberately ignored. First-set effort and the sparse-history threshold are heuristics.
    public static func startingTarget(
        original: [PlannedSet], own: [PlannedSet], count: Int, comparableHistory: Bool, bodyweight: Bool
    ) -> ExerciseTarget {
        let sets = (0..<max(0, count)).map { index in
            let baseline = own.isEmpty ? nil : own[min(index, own.count - 1)]
            let intended = original.isEmpty ? nil : original[min(index, original.count - 1)]
            return PlannedSet(
                weightKg: bodyweight ? nil : (comparableHistory ? baseline?.weightKg : nil),
                reps: intended?.reps ?? baseline?.reps ?? 8,
                targetRPE: min(intended?.targetRPE ?? baseline?.targetRPE ?? 7, comparableHistory ? 9 : 7)
            )
        }
        return ExerciseTarget(sets: sets, reasons: comparableHistory ? [.equipmentAdjusted] : [.noHistory])
    }
}
