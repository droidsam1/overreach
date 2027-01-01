import Domain

/// A load increase based on an estimated maximum needs usable ratings on every working set.
enum AutomaticEffortPolicy {
    static func hasUsableRatings(_ sets: [WorkoutSet], scheme: ProgressionScheme) -> Bool {
        let minimum: Double
        switch scheme {
        case .rpeBased, .repCycle: minimum = LoadPrescription.minimumReliableRPE
        default: minimum = 1
        }
        return !sets.isEmpty && sets.allSatisfy { (minimum...10).contains($0.rpe ?? 0) }
    }
}
