import Domain

/// Conservative coaching gates (first-progression, rir-estimation). The same-load and
/// RPE 6–10 boundaries are heuristics, not validated individual accuracy thresholds.
enum AutomaticEffortPolicy {
    /// Weekly RPE scaling must respect an earlier hold on load. Less assistance is harder.
    static func preservingHold(
        _ adjusted: ExerciseTarget, from base: ExerciseTarget, assisted: Bool
    ) -> ExerciseTarget {
        let holds: Set<ProgressionReason> = [
            .repeatWithoutEffort, .repeatWithoutComparableSets, .repeatWithoutUsableEstimate, .repeatAfterHighEffort,
            .holdLoadAfterHighEffort,
        ]
        guard base.reasons.contains(where: holds.contains), let last = base.sets.last else { return adjusted }
        var result = adjusted
        for index in result.sets.indices {
            let limit = (index < base.sets.count ? base.sets[index] : last).weightKg
            guard let limit, let load = result.sets[index].weightKg else { continue }
            result.sets[index].weightKg = assisted ? max(limit, load) : min(limit, load)
        }
        return result
    }

    /// Recheck the final dose against the latest load, even if the base target was equal to it.
    static func checkingFinalLoad(
        _ target: ExerciseTarget, latest: ExerciseExposure?, scheme: ProgressionScheme, assisted: Bool
    ) -> ExerciseTarget {
        guard let latest else { return target }
        let previous = latest.workingWeightKg
        let harder = { (load: Double) in assisted ? load < previous - 0.0001 : load > previous + 0.0001 }
        guard target.sets.contains(where: { $0.weightKg.map(harder) == true }) else { return target }
        let failure = latest.sets.contains { $0.kind == .failure }
        let highEffort = latest.setsAtWorkingWeight.contains { ($0.rpe ?? 0) > scheme.targetRPE + 0.5 }
        guard failure || highEffort || !hasUsableRatings(latest, scheme: scheme) else { return target }
        var result = target
        for index in result.sets.indices {
            if let load = result.sets[index].weightKg, harder(load) { result.sets[index].weightKg = previous }
        }
        let reason: ProgressionReason = hasMixedLoads(latest, scheme: scheme) ? .repeatWithoutComparableSets
            : failure || highEffort ? .repeatAfterHighEffort : .repeatWithoutEffort
        result.reasons.removeAll { $0.claimsProgress }
        if !result.reasons.contains(reason) { result.reasons.append(reason) }
        return result
    }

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
