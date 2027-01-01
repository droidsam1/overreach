import Domain

/// Conservative coaching gates (first-progression, rir-estimation). The same-load and
/// RPE 6–10 boundaries are heuristics, not validated individual accuracy thresholds.
enum AutomaticEffortPolicy {
    /// Weekly RPE scaling must respect an earlier hold on load. Less assistance is harder.
    static func preservingHold(
        _ adjusted: ExerciseTarget, from base: ExerciseTarget, assisted: Bool
    ) -> ExerciseTarget {
        let holds = base.reasons.contains { reason in
            switch reason {
            case .repeatWithoutEffort, .repeatWithLowRPE, .repeatWithoutComparableSets, .repeatWithoutUsableEstimate,
                 .repeatAfterHighEffort, .holdLoadAfterHighEffort, .repeatAfterMiss, .repeatBeforeLoadJump,
                 .repeatBeforeLargeRepRangeJump, .reducedAfterHighEffort, .belowRangeTwice,
                 .resetAfterMisses, .resetAfterHighEffortOrMisses:
                true
            default: false
            }
        }
        guard holds, let last = base.sets.last else { return adjusted }
        var result = adjusted
        for index in result.sets.indices {
            let limit = (index < base.sets.count ? base.sets[index] : last).weightKg
            guard let limit, let load = result.sets[index].weightKg else { continue }
            result.sets[index].weightKg = assisted ? max(limit, load) : min(limit, load)
        }
        return result
    }

    /// One decision for direct progression and weekly dose scaling.
    static func holdReason(_ latest: ExerciseExposure, scheme: ProgressionScheme) -> ProgressionReason? {
        if hasMixedLoads(latest, scheme: scheme) { return .repeatWithoutComparableSets }
        let failure = latest.sets.contains { $0.kind == .failure }
        let highEffort = latest.sets.contains { ($0.rpe ?? 0) > scheme.targetRPE + 0.5 }
        if failure || highEffort { return .repeatAfterHighEffort }
        if hasUsableRatings(latest, scheme: scheme) { return nil }
        let reasons = latest.sets.compactMap { sourceHoldReason($0, scheme: scheme) }
        return reasons.first ?? .repeatWithoutEffort
    }

    /// Cap each dose-induced increase at its own base set, including repeated extra sets.
    static func checkingFinalLoad(
        _ target: ExerciseTarget, base: ExerciseTarget, latest: ExerciseExposure?,
        scheme: ProgressionScheme, assisted: Bool
    ) -> ExerciseTarget {
        guard let latest, let last = base.sets.last, let lastSource = latest.sets.last else { return target }
        let sharedReason: ProgressionReason?
        if case let .linearLoad(sets, reps, rpe) = scheme,
           ProgressionTargets.isUnobserved(latest, sets: max(1, sets), reps: reps, rpe: rpe) {
            sharedReason = .repeatWithoutComparableSets
        } else {
            sharedReason = holdReason(latest, scheme: scheme)
        }
        var result = target
        var holds: Set<ProgressionReason> = []
        for index in result.sets.indices {
            let baseline = index < base.sets.count ? base.sets[index] : last
            let source = index < latest.sets.count ? latest.sets[index] : lastSource
            guard let limit = baseline.weightKg, let load = result.sets[index].weightKg else { continue }
            let harder = assisted ? load < limit - 0.0001 : load > limit + 0.0001
            let reason = sharedReason ?? sourceHoldReason(source, scheme: scheme)
            if harder, let reason {
                result.sets[index].weightKg = limit
                holds.insert(reason)
            }
        }
        if !holds.isEmpty {
            result.reasons.removeAll { $0.claimsProgress }
            let reasons: [ProgressionReason] = [
                .repeatWithoutComparableSets, .repeatAfterHighEffort, .repeatWithoutEffort, .repeatWithLowRPE,
            ]
            for reason in reasons where holds.contains(reason) && !result.reasons.contains(reason) {
                result.reasons.append(reason)
            }
        }
        return result
    }

    private static func sourceHoldReason(_ set: WorkoutSet, scheme: ProgressionScheme) -> ProgressionReason? {
        if set.kind == .failure || (set.rpe ?? 0) > scheme.targetRPE + 0.5 { return .repeatAfterHighEffort }
        let minimum: Double
        switch scheme {
        case .rpeBased, .repCycle: minimum = LoadPrescription.minimumReliableRPE
        default: minimum = 1
        }
        if let rpe = set.rpe, rpe >= 1, rpe < minimum { return .repeatWithLowRPE }
        return (minimum...10).contains(set.rpe ?? 0) ? nil : .repeatWithoutEffort
    }

    static func hasMixedLoads(_ exposure: ExerciseExposure, scheme: ProgressionScheme) -> Bool {
        switch scheme {
        case .rpeBased, .repCycle: exposure.setsAtWorkingWeight.count != exposure.sets.count
        default: false
        }
    }

    static func hasUsableRatings(_ exposure: ExerciseExposure, scheme: ProgressionScheme) -> Bool {
        let sets = exposure.sets
        let minimum: Double
        switch scheme {
        case .rpeBased, .repCycle:
            // Estimates can otherwise borrow a rating from a different load.
            guard exposure.setsAtWorkingWeight.count == sets.count else { return false }
            minimum = LoadPrescription.minimumReliableRPE
        default: minimum = 1
        }
        return !sets.isEmpty && sets.allSatisfy { (minimum...10).contains($0.rpe ?? 0) }
    }
}

extension ProgressionTargets {
    static func decisionExposure(_ history: [ExerciseExposure], scheme: ProgressionScheme) -> ExerciseExposure? {
        guard case let .linearLoad(sets, reps, rpe) = scheme else { return history.last }
        return history.last { !isUnobserved($0, sets: max(1, sets), reps: reps, rpe: rpe) } ?? history.last
    }

    static func isUnobserved(_ exposure: ExerciseExposure, sets: Int, reps: Int, rpe: Double) -> Bool {
        let standard = exposure.setsAtWorkingWeight
        return exposure.hasExcludedExecution && standard.count < sets
            && standard.allSatisfy { ($0.reps ?? 0) >= reps && ($0.rpe.map { $0 <= rpe + 0.5 } ?? true) }
            && !isClearlyHard(standard, target: max(rpe, exposure.prescribedRPE ?? 0))
    }
}
