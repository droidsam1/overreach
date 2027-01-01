import Domain

/// Conservative coaching gates (first-progression, rir-estimation). The same-load and
/// RPE 6–10 boundaries are heuristics, not validated individual accuracy thresholds.
enum AutomaticEffortPolicy {
    static func hasMixedLoads(_ exposure: ExerciseExposure, scheme: ProgressionScheme) -> Bool {
        switch scheme {
        case .rpeBased, .repCycle: exposure.setsAtWorkingWeight.count != exposure.sets.count
        default: false
        }
    }

    static func hasUsableRatings(_ exposure: ExerciseExposure, scheme: ProgressionScheme) -> Bool {
        let sets = exposure.setsAtWorkingWeight
        let minimum: Double
        switch scheme {
        case .rpeBased, .repCycle:
            // Estimates can otherwise borrow a rating from a different load.
            guard sets.count == exposure.sets.count else { return false }
            minimum = LoadPrescription.minimumReliableRPE
        default: minimum = 1
        }
        return !sets.isEmpty && sets.allSatisfy { (minimum...10).contains($0.rpe ?? 0) }
    }
}
