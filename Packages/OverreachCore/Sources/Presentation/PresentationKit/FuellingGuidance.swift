import Analytics

/// Text only; screens share the same explanation and never derive a training prescription from it.
import Domain

public struct FuellingGuidance: Sendable {
    public let needsClinician: Bool
    public let message: String
    public let reasons: [String]
    public let evidence: String
    public var disclaimer: String { HealthAdviceText.disclaimer }

    public static var clinicianMessage: String {
        L10n.text("Talk to a doctor about these signs. A clinician can assess the cause.")
    }

    public static var help: String {
        L10n.text(
            "See a doctor for a stress fracture or recurrent bone pain, fainting, rapid unplanned weight loss "
                + "or eating distress. For men, persistent loss of morning erections or low libido is also a "
                + "reason to see a doctor. These signs do not diagnose under-fuelling."
        )
    }

    public init?(cue: FuellingPattern.Result?, menstrualFlags: [MenstrualRedFlags.Reason], reportedConcern: Bool) {
        needsClinician = reportedConcern || !menstrualFlags.isEmpty
        guard needsClinician || cue != nil else { return nil }
        if needsClinician {
            message = Self.clinicianMessage
            reasons = menstrualFlags.map { flag in
                switch flag {
                case .absentPeriods: L10n.text("Periods absent for several months in confirmed records.")
                case .fewerThanFivePeriods: L10n.text("Fewer than five periods in a year of confirmed records.")
                case .repeatedLongCycles: L10n.text("Repeated cycles longer than 35 days.")
                }
            }
            evidence = L10n.format("Evidence: {1}", MenstrualRedFlags.evidence.level.displayName)
        } else {
            message = L10n.text(
                "Several signals point to under-recovery. Fuelling can be one cause, and overtraining or stress "
                    + "look the same. Consider eating more around training and talk to a doctor or sports dietitian."
            )
            reasons = (cue?.reasons ?? []).map { reason in
                switch reason {
                case .bodyMassDecline: L10n.text("A sustained body-mass trend decline.")
                case .lowEnergy: L10n.text("Repeated low energy check-ins.")
                case .flatOrFallingPerformance: L10n.text("Flat or falling comparable performance.")
                case .persistentHRVDeviation: L10n.text("HRV persistently outside your baseline.")
                case .irregularCycle: L10n.text("Missing or irregular natural cycles.")
                }
            }
            evidence = L10n.text("Evidence: limited. The signal combination and thresholds are heuristics.")
        }
    }
}
