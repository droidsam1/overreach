import Domain

/// Easier next targets after clearly high effort (`docs/evidence.md#high-effort-reduction`). Product heuristics.
extension ProgressionTargets {
    /// Effort this far above the target counts as clearly high.
    static let clearEffortMargin = 2.0

    /// Failed, or rated at least `clearEffortMargin` above the target.
    static func isClearlyHard(_ set: WorkoutSet, target: Double) -> Bool {
        set.kind == .failure || set.rpe.map { $0 >= target + clearEffortMargin && $0 <= 10 } == true
    }

    /// At least half of the sets were clearly hard.
    static func isClearlyHard(_ sets: [WorkoutSet], target: Double) -> Bool {
        !sets.isEmpty && sets.count(where: { isClearlyHard($0, target: target) }) * 2 >= sets.count
    }

    /// Typical reps that would have met `target`: each rated set's reps less the RPE above it (one RPE is about one
    /// rep in reserve), a failed set counting as RPE 10. The median, rounded down.
    private static func achievableReps(_ sets: [WorkoutSet], target: Double) -> Int? {
        median(sets.compactMap { set in
            let effort = set.kind == .failure ? 10 : set.rpe.flatMap { (0...10).contains($0) ? $0 : nil }
            guard let effort, let reps = set.reps else { return nil }
            return Double(reps) - (effort - target)
        }).map { Int($0.rounded(.down)) }
    }

    private static func median(_ values: [Double]) -> Double? {
        let values = values.sorted()
        guard !values.isEmpty else { return nil }
        let middle = values.count / 2
        return values.count.isMultiple(of: 2) ? (values[middle - 1] + values[middle]) / 2 : values[middle]
    }

    private static func typicalReps(_ sets: [WorkoutSet]) -> Double {
        median(sets.compactMap { $0.reps.map(Double.init) }) ?? 0
    }

    /// One step easier than `weight`: less load, or more help on assisted work. `nil` when there is no such step.
    static func easierLoad(than weight: Double, settings: ProgressionSettings) -> Double? {
        if let step = settings.assistanceStepKg {
            return step > 0 ? weight + step : nil
        }
        let step = settings.incrementKg > 0 ? settings.incrementKg : settings.reductionStepKg ?? 0
        guard step > 0, weight > 0 else { return nil }
        return max(0, weight - step)
    }

    /// Double progression: fewer reps at the same load, down to the bottom of the range; already there, one step
    /// easier. Unloaded work stays at the bottom.
    static func easierRepTarget(
        from last: ExerciseExposure, sets: Int, range: ClosedRange<Int>, rpe: Double, settings: ProgressionSettings
    ) -> ExerciseTarget? {
        let done = last.setsAtWorkingWeight
        let target = max(rpe, last.prescribedRPE ?? 0)
        guard isClearlyHard(done, target: target), let achievable = achievableReps(done, target: target) else {
            return nil
        }
        let weight = last.workingWeightKg
        let typical = typicalReps(done)
        let reason = ProgressionReason.reducedAfterHighEffort(onReducedDay: false)
        if typical > Double(range.lowerBound) {
            let reps = min(range.upperBound, max(range.lowerBound, achievable))
            guard Double(reps) < typical else { return nil }
            return uniform(sets: sets, weight: weight, reps: reps, rpe: rpe, reasons: [reason])
        }
        return easierLoad(than: weight, settings: settings).map {
            uniform(sets: sets, weight: $0, reps: range.lowerBound, rpe: rpe, reasons: [reason])
        }
    }

    /// The first session with default settings is repeated unless it was clearly too hard.
    static func easierBaseline(from last: ExerciseExposure, settings: ProgressionSettings) -> ExerciseTarget? {
        guard case let .doubleProgression(_, minimum, maximum, rpe) = settings.scheme,
              last.setsAtWorkingWeight.count == last.sets.count,
              isClearlyHard(last.sets, target: max(rpe, last.prescribedRPE ?? 0)) else { return nil }
        let range = min(minimum, maximum)...max(minimum, maximum)
        if typicalReps(last.sets) < Double(range.lowerBound) {
            return FirstProgression.lighterStart(from: last, settings: settings)
        }
        return easierRepTarget(from: last, sets: last.sets.count, range: range, rpe: rpe, settings: settings)
    }

    /// Estimate-based schemes: use the typical set instead of the best one and never go above the last load.
    static func easierEstimate(
        from last: ExerciseExposure, sets: Int, reps: Int, rpe: Double, settings: ProgressionSettings
    ) -> ExerciseTarget? {
        let done = last.setsAtWorkingWeight
        let weight = last.workingWeightKg
        let repeatsReps = Double(reps) >= typicalReps(done)
        let step = easierLoad(than: weight, settings: settings)
        var load = weight
        if settings.assistanceStepKg != nil {
            load = step ?? weight
        } else {
            if repeatsReps { load = step ?? weight }
            let estimates = done.compactMap { set -> Double? in
                guard let lifted = set.weightKg, let count = set.reps else { return nil }
                return LoadPrescription.estimatedOneRepMax(
                    weightKg: lifted, reps: count, rpe: set.kind == .failure ? 10 : set.rpe
                )
            }
            if let estimate = median(estimates),
               let fraction = LoadPrescription.fractionOfOneRepMax(reps: reps, rpe: rpe) {
                load = min(load, LoadPrescription.round(estimate * fraction, toIncrement: settings.incrementKg))
            }
        }
        guard load != weight || !repeatsReps else { return nil }
        return uniform(sets: sets, weight: load, reps: reps, rpe: rpe,
                       reasons: [.reducedAfterHighEffort(onReducedDay: false)])
    }

    /// Clearly high effort on a later reduced day, at a load no easier than the target's, makes that target easier.
    /// Easy or lighter reduced work changes nothing.
    static func applyingReducedDays(
        _ days: [ExerciseExposure], to target: ExerciseTarget, settings: ProgressionSettings
    ) -> ExerciseTarget {
        let rpe = settings.scheme.targetRPE
        guard let first = target.sets.first else { return target }
        let planned = first.weightKg ?? 0
        let day = days.last(where: { day in
            let load = day.workingWeightKg
            let asHard = settings.assistanceStepKg == nil ? load >= planned - 0.001 : load <= planned + 0.001
            return asHard && isClearlyHard(day.setsAtWorkingWeight, target: rpe)
        })
        guard let done = day?.setsAtWorkingWeight,
              let achievable = achievableReps(done, target: rpe),
              achievable < (target.sets.map(\.reps).max() ?? 0) else { return target }
        let sets = lowered(target.sets, done: done, achievable: achievable, settings: settings)
        guard sets != target.sets else { return target }
        return ExerciseTarget(sets: sets, reasons: [.reducedAfterHighEffort(onReducedDay: true)])
    }

    /// Fewer reps above the bottom of a range; otherwise one step less load, never more reps than planned.
    private static func lowered(
        _ planned: [PlannedSet], done: [WorkoutSet], achievable: Int, settings: ProgressionSettings
    ) -> [PlannedSet] {
        var floor: Int?
        if case let .doubleProgression(_, minimum, maximum, _) = settings.scheme {
            floor = min(minimum, maximum)
        }
        var reps = floor
        var load: Double?
        if let floor, typicalReps(done) > Double(floor), planned.contains(where: { $0.reps > floor }) {
            reps = max(floor, achievable)
        } else {
            load = easierLoad(than: planned.first?.weightKg ?? 0, settings: settings)
        }
        return planned.map { set in
            PlannedSet(weightKg: load ?? set.weightKg, reps: min(set.reps, reps ?? set.reps), targetRPE: set.targetRPE)
        }
    }
}

extension ProgressionReason {
    /// The target was made easier by logged effort, so no later hold may restore the previous work.
    var isReduction: Bool {
        switch self {
        case .reducedAfterHighEffort, .resetAfterHighEffortOrMisses: true
        default: false
        }
    }
}
