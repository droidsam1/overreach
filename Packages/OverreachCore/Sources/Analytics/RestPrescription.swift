import Domain

/// Practical starting rest, never a physiological recovery deadline.
public struct RestPrescription: Hashable, Sendable {
    public enum Basis: Hashable, Sendable {
        case explicit, multiJoint, isolation, unknownProfile, focus
    }

    public let seconds: Int
    public let basis: Basis
    public let evidence: EvidenceReference

    public static let defaultEvidence = EvidenceReference(key: "exercise-rest-defaults", level: .heuristic)

    /// Only known profiles classify demand; equipment, muscle count and body region do not.
    /// Unilateral catalog movements are lunges, split squats and hinges. Accessory/core/power profiles
    /// are ambiguous and keep the 90-second hypertrophy fallback without claiming isolation.
    /// Strength, mixed and endurance retain 180, 120 and 30 seconds for every profile.
    public static func resolve(
        focus: TrainingFocus?, profile: ExerciseProgressionProfile?, explicitRest: Int? = nil
    ) -> RestPrescription {
        if let explicitRest {
            return RestPrescription(seconds: explicitRest, basis: .explicit, evidence: defaultEvidence)
        }
        let focus = focus ?? .hypertrophy
        guard focus == .hypertrophy else {
            return RestPrescription(seconds: FocusPrescription.for(focus).defaultRestSeconds,
                                    basis: .focus, evidence: defaultEvidence)
        }
        switch profile {
        case .primary, .deadlift, .compound, .unilateral, .bodyweightStrength, .assistedBodyweight:
            return RestPrescription(seconds: 120, basis: .multiJoint, evidence: defaultEvidence)
        case .isolation:
            return RestPrescription(seconds: 90, basis: .isolation, evidence: defaultEvidence)
        default:
            return RestPrescription(seconds: 90, basis: .unknownProfile, evidence: defaultEvidence)
        }
    }
}
