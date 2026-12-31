import Domain

/// Coaching defaults for automatic targets. Explicit prescriptions take precedence.
public enum ExerciseProgressionDefaults {
    public static let evidence = EvidenceReference(key: "exercise-progression-profiles", level: .heuristic)

    public static func scheme(for exercise: Exercise?, focus: TrainingFocus?) -> ProgressionScheme {
        guard let exercise, let profile = exercise.effectiveProgressionProfile else {
            return .default
        }
        if focus == .strength && allowsHeavyProgression(profile) {
            return FocusPrescription.for(.strength).defaultScheme
        }
        let range = switch profile {
        case .primary, .compound, .dynamicCore: 6...12
        case .deadlift: 5...8
        case .unilateral: 8...12
        case .bodyweightStrength, .assistedBodyweight: 5...10
        case .bodyweightAccessory, .isolation: 8...15
        case .highRepAccessory: 12...20
        case .isometric, .power, .conditioning: 8...12
        }
        return .doubleProgression(sets: 3, minReps: range.lowerBound, maxReps: range.upperBound, targetRPE: 8)
    }

    /// What a lift is known to train, for judging a pairing with running (`concurrent-training-quality`).
    public enum TrainingQuality: Hashable, Sendable, CaseIterable {
        case power, maximalStrength, size
    }

    /// Only confirmed information counts: the exercise's profile says it is power work, the athlete's priority lifts
    /// say its 1RM matters, and a hypertrophy goal says size does. Empty for an unknown exercise or goal. It never
    /// changes the progression `scheme(for:focus:)` gives.
    public static func qualities(of exercise: Exercise, goal: TrainingGoal?) -> Set<TrainingQuality> {
        guard let profile = exercise.effectiveProgressionProfile else { return [] }
        if profile == .power { return [.power] }
        var qualities: Set<TrainingQuality> = []
        if goal?.priorityLifts.contains(exercise.id) == true && allowsHeavyProgression(profile) {
            qualities.insert(.maximalStrength)
        }
        if goal?.kind == .hypertrophy && profile != .isometric && profile != .conditioning {
            qualities.insert(.size)
        }
        return qualities
    }

    static func allowsHeavyProgression(_ profile: ExerciseProgressionProfile) -> Bool {
        switch profile {
        case .primary, .deadlift, .bodyweightStrength: true
        default: false
        }
    }
}
