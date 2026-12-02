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

    static func allowsHeavyProgression(_ profile: ExerciseProgressionProfile) -> Bool {
        switch profile {
        case .primary, .deadlift, .bodyweightStrength: true
        default: false
        }
    }
}
