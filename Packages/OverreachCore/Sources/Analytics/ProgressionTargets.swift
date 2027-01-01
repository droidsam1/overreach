import Domain
import Foundation

/// One planned set. `weightKg` is `nil` when there is no history to base it on.
public struct PlannedSet: Hashable, Codable, Sendable {
    public var weightKg: Double?
    public var reps: Int
    public var targetRPE: Double

    public init(weightKg: Double?, reps: Int, targetRPE: Double) {
        self.weightKg = weightKg
        self.reps = reps
        self.targetRPE = targetRPE
    }
}

/// Why a target is what it is. Each reason carries its evidence (ADR-0012).
public enum ProgressionReason: Hashable, Codable, Sendable {
    case noHistory
    case repeatBaseline
    case lighterStartForProfile
    case repeatWithoutEffort
    case repeatWithoutComparableSets
    case repeatWithoutUsableEstimate
    case repeatAfterHighEffort
    /// Linear load: every rep was done, but above the target effort.
    case holdLoadAfterHighEffort
    case repeatBeforeLoadJump
    case repeatBeforeLargeRepRangeJump
    case topOfRangeReached(reps: Int)
    case addRepsBeforeLoad
    case belowRangeTwice
    case allRepsCompleted
    case repeatAfterMiss(consecutiveMisses: Int)
    case resetAfterMisses(consecutiveMisses: Int)
    /// A linear-load reset where at least one of the counted sessions completed its reps at high effort.
    case resetAfterHighEffortOrMisses(consecutiveSessions: Int)
    /// Half or more of the latest working sets were far above the target effort, so the target got easier.
    case reducedAfterHighEffort(onReducedDay: Bool)
    /// An estimate from assisted sets cannot set a new load, so the help stays.
    case holdAssistance
    case nextRepBlock(reps: Int)
    case loadFromEstimatedOneRepMax(estimateKg: Double, percent: Double)
    case noLoadIncrementAvailable
    case equipmentAdjusted
    /// An accepted deload week: fewer sets, less load and an RPE cap (ADR-0027).
    case deloadWeek(sets: Int, loadReduction: Double, maximumRPE: Double)
    case rotationEffortCap(maximumRPE: Double)
    case lightEffortCap(maximumRPE: Double)
    case strengthMaintenance
    /// The plan gives this week of the block other sets or efforts (`TrainingBlock.WeekAdjustment`).
    case plannedWeek(week: Int, sets: Int, rpeOffset: Double)
    /// An accepted first-session option after a strength break; its dose is a product heuristic.
    case returnSession(daysOff: Int)

    public var evidence: EvidenceReference {
        switch self {
        case .repeatBaseline, .repeatWithoutEffort, .repeatWithoutComparableSets, .repeatAfterHighEffort,
             .repeatBeforeLoadJump, .repeatWithoutUsableEstimate:
            ProgressionEvidence.firstExposure
        case .noHistory, .repeatAfterMiss, .resetAfterMisses, .belowRangeTwice, .nextRepBlock:
            ProgressionEvidence.stallHeuristics
        case .holdLoadAfterHighEffort, .resetAfterHighEffortOrMisses:
            ProgressionEvidence.linearEffortHold
        case .topOfRangeReached, .addRepsBeforeLoad, .allRepsCompleted, .noLoadIncrementAvailable:
            ProgressionEvidence.loadOrRepProgression
        case .equipmentAdjusted, .repeatBeforeLargeRepRangeJump, .holdAssistance:
            ProgressionEvidence.equipmentAdjustedTarget
        case .lighterStartForProfile, .loadFromEstimatedOneRepMax:
            ProgressionEvidence.rirBasedRPE
        case .reducedAfterHighEffort:
            ProgressionEvidence.highEffortReduction
        case .lightEffortCap:
            EasyStrengthAdjustment.evidence
        case .rotationEffortCap:
            RotationAdjustment.evidence
        case .strengthMaintenance:
            StrengthMaintenance.evidence
        case .deloadWeek:
            ProgressionEvidence.deloadDesign
        case .plannedWeek:
            // The plan chooses the weekly dose; the app applies it.
            ProgressionEvidence.volumeDoseResponse
        case .returnSession:
            ProgressionEvidence.returnSessionDose
        }
    }
}

/// The next session for one exercise.
public struct ExerciseTarget: Hashable, Codable, Sendable {
    public var sets: [PlannedSet]
    public var reasons: [ProgressionReason]

    public init(recorded: RecordedExerciseTarget) {
        self.init(
            sets: recorded.sets.map { PlannedSet(weightKg: $0.weightKg, reps: $0.reps, targetRPE: $0.targetRPE) },
            reasons: [.equipmentAdjusted]
        )
    }

    public init(sets: [PlannedSet], reasons: [ProgressionReason]) {
        self.sets = sets
        self.reasons = reasons
    }
}

/// Next-session targets from history (`docs/design/progression-engine.md`). Pure and deterministic.
public enum ProgressionTargets {
    /// The logger and previews use the same history and setting priorities.
    public static let historyWindow: TimeInterval = 365 * 86_400

    /// The settings an exercise is progressed with: the stored ones, else the exercise's defaults (a 2.5 kg increment
    /// when the exercise is no longer in the catalog) with the focus's scheme; a routine's prescription wins. Every
    /// screen resolves settings here (ADR-0035).
    public static func settings(
        for exercise: Exercise?, stored: ProgressionSettings?, focus: TrainingFocus? = nil,
        prescription: ProgressionScheme? = nil, weightUnit: WeightUnit = .kilograms
    ) -> ProgressionSettings {
        let defaultIncrement = ProgressionSettings.defaultIncrement(for: .other, weightUnit: weightUnit)
        var settings = stored ?? exercise.map { ProgressionSettings(for: $0, weightUnit: weightUnit) }
            ?? ProgressionSettings(incrementKg: defaultIncrement)
        if stored == nil {
            settings.scheme = ExerciseProgressionDefaults.scheme(for: exercise, focus: focus)
            // More counterweight reduces the training load. Use reps unless the athlete prescribes a scheme.
            if prescription == nil, exercise?.effectiveProgressionProfile == .assistedBodyweight {
                settings.incrementKg = 0
            }
        }
        if let prescription {
            settings.scheme = prescription
            // A routine's prescription replaces a choice made from a logged baseline.
            settings.requiresLoggedEffort = nil
        }
        if let exercise, exercise.effectiveProgressionProfile == .assistedBodyweight {
            // Logged weight is help: an easier target adds it. An automatic increment of 0 only stops new load.
            settings.assistanceStepKg = settings.incrementKg > 0 ? settings.incrementKg
                : ProgressionSettings.defaultIncrement(for: exercise.equipment, weightUnit: weightUnit)
        } else if exercise?.equipment == .bodyweight, settings.incrementKg <= 0 {
            settings.reductionStepKg = ProgressionSettings.defaultIncrement(for: .other, weightUnit: weightUnit)
        }
        return settings
    }

    /// Tolerance on RPE when deciding whether a set was "easy enough" to progress.
    static let rpeTolerance = 0.5
    /// Consecutive misses at the same load before a linear-load reset.
    static let missesBeforeReset = 3
    /// Load kept after a linear-load reset.
    static let resetFactor = 0.9

    /// Target for the next exposure, given past exposures (oldest first).
    public static func next(
        history: [ExerciseExposure], settings: ProgressionSettings, startFromBaseline: Bool = false,
        weightUnit: WeightUnit = .kilograms
    ) -> ExerciseTarget {
        let target = countingTarget(
            history: history, settings: settings, startFromBaseline: startFromBaseline, weightUnit: weightUnit
        )
        return applyingReducedDays(reducedDays(sinceLastComparableIn: history), to: target, settings: settings)
    }

    /// The target from the sessions that count for progression.
    private static func countingTarget(
        history: [ExerciseExposure], settings: ProgressionSettings, startFromBaseline: Bool, weightUnit: WeightUnit
    ) -> ExerciseTarget {
        let history = history.filter { !$0.usesDifferentEquipment }
        let scheme = settings.scheme
        guard let last = history.last else {
            let reps = firstTargetReps(of: scheme)
            let sets = Array(repeating: PlannedSet(weightKg: nil, reps: reps, targetRPE: scheme.targetRPE), count: scheme.sets)
            return ExerciseTarget(sets: sets, reasons: [.noHistory])
        }

        if startFromBaseline, history.count == 1, FirstProgression.isUsable(last) {
            return easierBaseline(from: last, settings: settings)
                ?? FirstProgression.repeatSets(from: last, rpe: scheme.targetRPE, reason: .repeatBaseline)
        }
        if settings.requiresLoggedEffort == true,
           let lighter = FirstProgression.lighterStart(from: last, settings: settings) {
            return lighter
        }
        var target = nextTarget(history: history, last: last, settings: settings)
        // Align new loads to a pound grid when the configured jump uses quarter-pound steps.
        // Keep values from history and preserve custom jumps configured on a metric grid.
        let incrementInPounds = settings.incrementKg / WeightUnit.pounds.kilogramsPerUnit
        if weightUnit == .pounds, incrementInPounds > 0,
           abs(incrementInPounds * 4 - (incrementInPounds * 4).rounded()) < 0.000_001 {
            let previous = last.workingWeightKg
            for index in target.sets.indices {
                guard let load = target.sets[index].weightKg, load != previous else { continue }
                target.sets[index].weightKg = LoadPrescription.round(load, toIncrement: settings.incrementKg)
            }
        }
        // A reduction outranks the holds below, which repeat the last work or block added assistance.
        if target.reasons.contains(where: \.isReduction) {
            return target
        }
        if settings.requiresLoggedEffort == true,
           let hold = FirstProgression.hold(from: last, settings: settings) {
            return hold
        }
        if let hold = holdLoadIncrease(target, from: last, settings: settings) {
            return hold
        }
        // The cap is on lifted load; a share of the help says nothing about it.
        if settings.requiresLoggedEffort == true, settings.assistanceStepKg == nil,
           FirstProgression.isOversizedLoadStep(target, from: last, scheme: scheme) {
            return FirstProgression.repeatSets(from: last, rpe: scheme.targetRPE, reason: .repeatBeforeLoadJump)
        }
        return target
    }

    /// An easier target or more repetitions at the same load can still be offered without logged effort.
    private static func holdLoadIncrease(
        _ target: ExerciseTarget, from last: ExerciseExposure, settings: ProgressionSettings
    ) -> ExerciseTarget? {
        let workingWeight = last.workingWeightKg
        let assisted = settings.assistanceStepKg != nil
        // Harder means more weight, or less help on assisted work.
        let isHarder = { (load: Double) in
            assisted ? load < workingWeight - 0.0001 : load > workingWeight + 0.0001
        }
        guard target.sets.contains(where: { isHarder($0.weightKg ?? workingWeight) })
        else { return nil }
        let failure = last.sets.contains { $0.kind == .failure }
        if !failure, AutomaticEffortPolicy.hasUsableRatings(last, scheme: settings.scheme) { return nil }
        let topReps = target.reasons.compactMap { reason -> Int? in
            if case let .topOfRangeReached(reps) = reason { return reps }
            return nil
        }.first
        let sets = target.sets.map { set in
            let load = set.weightKg ?? workingWeight
            return PlannedSet(weightKg: isHarder(load) ? workingWeight : load,
                              reps: topReps ?? set.reps, targetRPE: set.targetRPE)
        }
        let reason: ProgressionReason = AutomaticEffortPolicy.hasMixedLoads(last, scheme: settings.scheme)
            ? .repeatWithoutComparableSets : failure ? .repeatAfterHighEffort : .repeatWithoutEffort
        return ExerciseTarget(sets: sets, reasons: [reason])
    }

    private static func nextTarget(
        history: [ExerciseExposure], last: ExerciseExposure, settings: ProgressionSettings
    ) -> ExerciseTarget {
        switch settings.scheme {
        case let .doubleProgression(sets, minReps, maxReps, rpe):
            return doubleProgression(
                history: history, last: last, sets: max(1, sets),
                range: min(minReps, maxReps)...max(minReps, maxReps), rpe: rpe, settings: settings
            )
        case let .linearLoad(sets, reps, rpe):
            return linearLoad(history: history, last: last, sets: max(1, sets), reps: reps, rpe: rpe,
                              settings: settings)
        case let .repCycle(sets, blocks, rpe):
            return repCycle(history: history, last: last, sets: max(1, sets), blocks: blocks, rpe: rpe,
                            settings: settings)
        case let .rpeBased(sets, reps, rpe):
            return estimateBased(history: history, last: last, sets: max(1, sets), reps: reps, rpe: rpe,
                                 settings: settings, extraReasons: [])
        }
    }

    /// Whether `exposure` met `target`: every planned set done at ≥ the planned load and ≥ the planned reps.
    /// `nil` when the target had no loads (no history yet).
    public static func didMeet(_ target: ExerciseTarget, in exposure: ExerciseExposure) -> Bool? {
        guard target.sets.allSatisfy({ $0.weightKg != nil }) else { return nil }
        // An explicitly changed set is not a missed standard set.
        if exposure.hasExcludedExecution && exposure.sets.count < target.sets.count { return nil }
        for (index, planned) in target.sets.enumerated() {
            guard index < exposure.sets.count else { return false }
            let done = exposure.sets[index]
            if (done.weightKg ?? 0) < (planned.weightKg ?? 0) - 0.001 { return false }
            if (done.reps ?? 0) < planned.reps { return false }
        }
        return true
    }

    // MARK: - Schemes

    private static func doubleProgression(
        history: [ExerciseExposure], last: ExerciseExposure, sets: Int,
        range: ClosedRange<Int>, rpe: Double, settings: ProgressionSettings
    ) -> ExerciseTarget {
        let increment = settings.incrementKg
        let weight = last.workingWeightKg
        let done = last.setsAtWorkingWeight
        let reachedTop = done.count >= sets && done.allSatisfy { set in
            set.kind != .failure && (set.reps ?? 0) >= range.upperBound && rpeAllowsProgress(set.rpe, target: rpe)
        }

        if reachedTop {
            // On assisted work the next step is less help.
            if increment > 0, settings.assistanceStepKg != nil, let harder = lessHelp(than: weight, by: increment) {
                return uniform(sets: sets, weight: harder, reps: range.lowerBound, rpe: rpe,
                               reasons: [.topOfRangeReached(reps: range.upperBound)])
            }
            guard increment > 0, settings.assistanceStepKg == nil else {
                return uniform(sets: sets, weight: weight, reps: range.upperBound, rpe: rpe,
                               reasons: [.topOfRangeReached(reps: range.upperBound), .noLoadIncrementAvailable])
            }
            if isLargeRepRangeJump(from: weight, to: weight + increment, range: range, rpe: rpe) {
                return uniform(sets: sets, weight: weight, reps: range.upperBound, rpe: rpe,
                               reasons: [.repeatBeforeLargeRepRangeJump])
            }
            return uniform(sets: sets, weight: weight + increment, reps: range.lowerBound, rpe: rpe,
                           reasons: [.topOfRangeReached(reps: range.upperBound)])
        }

        let belowRange = { (exposure: ExerciseExposure) in
            exposure.setsAtWorkingWeight.contains { ($0.reps ?? 0) < range.lowerBound }
        }
        if history.count >= 2, increment > 0, belowRange(last),
           belowRange(history[history.count - 2]),
           abs(history[history.count - 2].workingWeightKg - weight) < 0.001,
           // On assisted work the easier step is more help, never less.
           let easier = easierLoad(than: weight, settings: settings) {
            return uniform(sets: sets, weight: easier, reps: range.lowerBound, rpe: rpe,
                           reasons: [.belowRangeTwice])
        }

        if let easier = easierRepTarget(
            from: last, sets: sets, range: range, rpe: rpe, settings: settings
        ) {
            return easier
        }

        return nextRepTargets(from: done, weight: weight, sets: sets, range: range, rpe: rpe)
    }

    /// Moving to the low end of the range can absorb a large change in weight.
    private static func isLargeRepRangeJump(
        from previous: Double, to next: Double, range: ClosedRange<Int>, rpe: Double
    ) -> Bool {
        guard previous > 0,
              let previousFraction = LoadPrescription.fractionOfOneRepMax(reps: range.upperBound, rpe: rpe),
              let nextFraction = LoadPrescription.fractionOfOneRepMax(reps: range.lowerBound, rpe: rpe)
        else { return false }
        let previousDemand = previous / previousFraction
        let nextDemand = next / nextFraction
        return nextDemand > previousDemand * 1.05 + 0.0001
    }

    private static func nextRepTargets(
        from done: [WorkoutSet], weight: Double, sets: Int, range: ClosedRange<Int>, rpe: Double
    ) -> ExerciseTarget {
        var heldForEffort = false
        let planned = (0..<sets).map { index -> PlannedSet in
            guard index < done.count, let previous = done[index].reps else {
                return PlannedSet(weightKg: weight, reps: range.lowerBound, targetRPE: rpe)
            }
            if done[index].kind == .failure || !rpeAllowsProgress(done[index].rpe, target: rpe) {
                heldForEffort = true
                return PlannedSet(weightKg: weight, reps: min(range.upperBound, previous), targetRPE: rpe)
            }
            let reps = min(range.upperBound, max(range.lowerBound, previous + 1))
            return PlannedSet(weightKg: weight, reps: reps, targetRPE: rpe)
        }
        return ExerciseTarget(sets: planned, reasons: [heldForEffort ? .repeatAfterHighEffort : .addRepsBeforeLoad])
    }

    private static func linearLoad(
        history: [ExerciseExposure], last: ExerciseExposure, sets: Int, reps: Int, rpe: Double,
        settings: ProgressionSettings
    ) -> ExerciseTarget {
        // A partial exposure can establish a miss, but cannot establish full completion.
        let unobserved = { (exposure: ExerciseExposure) -> Bool in
            let standard = exposure.setsAtWorkingWeight
            return exposure.hasExcludedExecution && standard.count < sets
                && standard.allSatisfy {
                    ($0.reps ?? 0) >= reps && rpeAllowsProgress($0.rpe, target: rpe)
                }
                && !isClearlyHard(standard, target: max(rpe, exposure.prescribedRPE ?? 0))
        }
        if unobserved(last) {
            let observed = history.filter { !unobserved($0) }
            if let previous = observed.last {
                return linearLoad(
                    history: observed, last: previous, sets: sets, reps: reps, rpe: rpe, settings: settings
                )
            }
            return uniform(sets: sets, weight: last.workingWeightKg, reps: reps, rpe: rpe, reasons: [.repeatBaseline])
        }
        let increment = settings.incrementKg
        let weight = last.workingWeightKg
        let completedReps = { (exposure: ExerciseExposure) -> Bool in
            let done = exposure.setsAtWorkingWeight
            return done.count >= sets && done.allSatisfy { ($0.reps ?? 0) >= reps }
        }
        let succeeded = { (exposure: ExerciseExposure) -> Bool in
            completedReps(exposure)
                && exposure.setsAtWorkingWeight.allSatisfy { rpeAllowsProgress($0.rpe, target: rpe) }
                && !isClearlyHard(exposure.setsAtWorkingWeight, target: max(rpe, exposure.prescribedRPE ?? 0))
        }

        if succeeded(last) {
            let harder = settings.assistanceStepKg == nil ? weight + increment : lessHelp(than: weight, by: increment)
            guard increment > 0, let harder else {
                return uniform(sets: sets, weight: weight, reps: reps, rpe: rpe,
                               reasons: [.allRepsCompleted, .noLoadIncrementAvailable])
            }
            return uniform(sets: sets, weight: harder, reps: reps, rpe: rpe, reasons: [.allRepsCompleted])
        }

        var misses = 0
        var includesHighEffort = false
        for exposure in history.reversed() {
            if unobserved(exposure) { continue }
            guard abs(exposure.workingWeightKg - weight) < 0.001, !succeeded(exposure) else { break }
            misses += 1
            includesHighEffort = includesHighEffort || completedReps(exposure)
        }
        if misses >= missesBeforeReset {
            // A tenth of the help would make assisted work harder: add one step of help instead.
            let reset = settings.assistanceStepKg.map { weight + $0 }
                ?? resetLoad(from: weight, increment: increment)
            let reason: ProgressionReason = includesHighEffort
                ? .resetAfterHighEffortOrMisses(consecutiveSessions: misses)
                : .resetAfterMisses(consecutiveMisses: misses)
            return uniform(sets: sets, weight: reset, reps: reps, rpe: rpe, reasons: [reason])
        }
        if isClearlyHard(last.setsAtWorkingWeight, target: max(rpe, last.prescribedRPE ?? 0)),
           let easier = easierLoad(than: weight, settings: settings) {
            return uniform(sets: sets, weight: easier, reps: reps, rpe: rpe,
                           reasons: [.reducedAfterHighEffort(onReducedDay: false)])
        }
        let reason: ProgressionReason = completedReps(last)
            ? .holdLoadAfterHighEffort : .repeatAfterMiss(consecutiveMisses: misses)
        return uniform(sets: sets, weight: weight, reps: reps, rpe: rpe, reasons: [reason])
    }

    private static func repCycle(
        history: [ExerciseExposure], last: ExerciseExposure, sets: Int, blocks: [Int], rpe: Double,
        settings: ProgressionSettings
    ) -> ExerciseTarget {
        let blocks = blocks.filter { $0 > 0 }
        guard !blocks.isEmpty else {
            return estimateBased(history: history, last: last, sets: sets, reps: 8, rpe: rpe, settings: settings,
                                 extraReasons: [])
        }
        let lastReps = last.setsAtWorkingWeight.compactMap(\.reps).sorted()
        let typical = lastReps.isEmpty ? blocks[0] : lastReps[lastReps.count / 2]
        let current = blocks.indices.min { abs(blocks[$0] - typical) < abs(blocks[$1] - typical) } ?? 0
        let nextReps = blocks[(current + 1) % blocks.count]
        return estimateBased(history: history, last: last, sets: sets, reps: nextReps, rpe: rpe, settings: settings,
                             extraReasons: [.nextRepBlock(reps: nextReps)])
    }

    /// Load = latest estimated 1RM × fraction for reps @ RPE. Falls back to repeating the last load.
    private static func estimateBased(
        history: [ExerciseExposure], last: ExerciseExposure, sets: Int, reps: Int, rpe: Double,
        settings: ProgressionSettings, extraReasons: [ProgressionReason]
    ) -> ExerciseTarget {
        let increment = settings.incrementKg
        let reps = max(1, reps)
        if isClearlyHard(last.setsAtWorkingWeight, target: max(rpe, last.prescribedRPE ?? 0)),
           let easier = easierEstimate(from: last, sets: sets, reps: reps, rpe: rpe, settings: settings) {
            return easier
        }
        if settings.assistanceStepKg != nil {
            return uniform(sets: sets, weight: last.workingWeightKg, reps: reps, rpe: rpe,
                           reasons: extraReasons + [.holdAssistance])
        }
        let estimate = last.bestEstimatedOneRepMax
        guard let estimate, let fraction = LoadPrescription.fractionOfOneRepMax(reps: reps, rpe: rpe) else {
            return uniform(sets: sets, weight: last.workingWeightKg, reps: reps, rpe: rpe,
                           reasons: [.repeatWithoutUsableEstimate])
        }
        let weight = LoadPrescription.round(estimate * fraction, toIncrement: increment)
        let reason = ProgressionReason.loadFromEstimatedOneRepMax(estimateKg: estimate, percent: fraction * 100)
        return uniform(sets: sets, weight: weight, reps: reps, rpe: rpe, reasons: extraReasons + [reason])
    }

    // MARK: - Helpers

    private static func rpeAllowsProgress(_ rpe: Double?, target: Double) -> Bool {
        guard let rpe else { return true }
        return rpe <= target + rpeTolerance
    }

    static func uniform(
        sets: Int, weight: Double, reps: Int, rpe: Double, reasons: [ProgressionReason]
    ) -> ExerciseTarget {
        ExerciseTarget(
            sets: Array(repeating: PlannedSet(weightKg: weight, reps: reps, targetRPE: rpe), count: sets),
            reasons: reasons
        )
    }

    private static func firstTargetReps(of scheme: ProgressionScheme) -> Int {
        switch scheme {
        case let .doubleProgression(_, minReps, _, _): minReps
        case let .linearLoad(_, reps, _), let .rpeBased(_, reps, _): reps
        case let .repCycle(_, blocks, _): blocks.first ?? 8
        }
    }
}
