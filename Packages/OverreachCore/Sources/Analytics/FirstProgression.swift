import Domain

/// Presets and safeguards for choosing a progression from one logged session.
public enum FirstProgression {
    public enum Strategy: String, Hashable, Codable, Sendable {
        case repetitions, load, wave
    }

    public struct Choice: Hashable, Codable, Sendable {
        public let strategy: Strategy
        public let settings: ProgressionSettings
        public let target: ExerciseTarget
    }

    public static func choices(
        from last: ExerciseExposure, settings: ProgressionSettings, exercise: Exercise? = nil,
        focus: TrainingFocus? = nil
    ) -> [Choice] {
        guard isUsable(last) else { return [] }
        let reps = last.sets.compactMap(\.reps)
        let weight = last.workingWeightKg
        guard let minimum = reps.min(), let maximum = reps.max(),
              maximum <= 48, reps.count <= 10, maximum - minimum <= 3,
              last.setsAtWorkingWeight.count == last.sets.count,
              weight > 0 || settings.incrementKg == 0 else { return [] }

        if let exercise, !allowsBaselineStrategies(for: exercise, focus: focus) {
            return repChoice(from: last, settings: settings, exercise: exercise, reps: reps)
        }

        let count = reps.count
        let rpe = settings.scheme.targetRPE
        let upperBound = maximum + 2
        var choices = [choice(.repetitions, scheme: .doubleProgression(
            sets: count, minReps: minimum, maxReps: upperBound, targetRPE: rpe
        ), from: last, settings: settings)]

        guard minimum == maximum, weight > 0, settings.incrementKg > 0 else { return choices }
        if settings.incrementKg <= weight * 0.05 {
            choices.append(choice(.load, scheme: .linearLoad(sets: count, reps: minimum, targetRPE: rpe),
                                  from: last, settings: settings))
        }

        if (4...10).contains(minimum) {
            let wave = choice(.wave, scheme: .repCycle(
                sets: count, repBlocks: [minimum + 2, minimum, minimum - 2], targetRPE: rpe
            ), from: last, settings: settings)
            if let nextWeight = wave.target.sets.first?.weightKg, nextWeight > weight {
                choices.append(wave)
            }
        }
        return choices
    }

    private static func allowsBaselineStrategies(for exercise: Exercise, focus: TrainingFocus?) -> Bool {
        guard let profile = exercise.effectiveProgressionProfile else { return false }
        return focus == .strength && ExerciseProgressionDefaults.allowsHeavyProgression(profile)
    }

    private static func repChoice(
        from last: ExerciseExposure, settings: ProgressionSettings, exercise: Exercise, reps: [Int]
    ) -> [Choice] {
        switch exercise.effectiveProgressionProfile {
        case .isometric, .power, .conditioning: return []
        default: break
        }
        guard case let .doubleProgression(_, lower, upper, rpe) = settings.scheme,
              let minimum = reps.min() else { return [] }
        let proposal = choice(.repetitions, scheme: .doubleProgression(
            sets: reps.count, minReps: lower, maxReps: upper, targetRPE: rpe
        ), from: last, settings: settings)
        guard minimum >= lower || proposal.target.reasons.contains(.lighterStartForProfile) else { return [] }
        return [proposal]
    }

    /// The last load was used for fewer reps than the suggested range. Move down by selectable steps.
    static func lighterStart(from last: ExerciseExposure, settings: ProgressionSettings) -> ExerciseTarget? {
        guard case let .doubleProgression(sets, minimum, _, rpe) = settings.scheme else { return nil }
        if settings.assistanceStepKg != nil {
            return moreHelpStart(from: last, settings: settings)
        }
        guard settings.incrementKg.isFinite, settings.incrementKg > 0 else { return nil }
        let weight = last.workingWeightKg
        let working = last.setsAtWorkingWeight
        guard weight.isFinite, weight > settings.incrementKg,
              !working.isEmpty, working.count == last.sets.count,
              let fraction = LoadPrescription.fractionOfOneRepMax(reps: minimum, rpe: rpe) else { return nil }
        let estimates = working.compactMap { set -> Double? in
            guard let reps = set.reps, reps < minimum, let effort = set.rpe,
                  (LoadPrescription.minimumReliableRPE...10).contains(effort) else { return nil }
            return LoadPrescription.estimatedOneRepMax(weightKg: weight, reps: reps, rpe: effort)
        }
        guard estimates.count == working.count, let estimate = estimates.min() else { return nil }
        let steps = max(1, ((weight - estimate * fraction) / settings.incrementKg).rounded(.up))
        let lighter = weight - steps * settings.incrementKg
        guard lighter > 0 else { return nil }
        return ExerciseTarget(
            sets: Array(repeating: PlannedSet(weightKg: lighter, reps: minimum, targetRPE: rpe), count: max(1, sets)),
            reasons: [.lighterStartForProfile]
        )
    }

    /// Assisted work that missed the range gets one step more help: help cannot be turned into an estimate.
    private static func moreHelpStart(from last: ExerciseExposure, settings: ProgressionSettings) -> ExerciseTarget? {
        guard case let .doubleProgression(sets, minimum, _, rpe) = settings.scheme else { return nil }
        let working = last.setsAtWorkingWeight
        let missed = !working.isEmpty && working.count == last.sets.count && working.allSatisfy { set in
            guard let reps = set.reps, reps < minimum, let effort = set.rpe else { return false }
            return (LoadPrescription.minimumReliableRPE...10).contains(effort)
        }
        guard missed, let help = ProgressionTargets.easierLoad(than: last.workingWeightKg, settings: settings)
        else { return nil }
        return ExerciseTarget(
            sets: Array(repeating: PlannedSet(weightKg: help, reps: minimum, targetRPE: rpe), count: max(1, sets)),
            reasons: [.lighterStartForProfile]
        )
    }

    static func isUsable(_ exposure: ExerciseExposure) -> Bool {
        !exposure.sets.isEmpty && exposure.sets.allSatisfy {
            let weight = $0.weightKg ?? 0
            return weight.isFinite && weight >= 0
        }
    }

    static func repeatSets(from exposure: ExerciseExposure, rpe: Double, reason: ProgressionReason) -> ExerciseTarget {
        ExerciseTarget(
            sets: exposure.sets.compactMap { set in
                set.reps.map { PlannedSet(weightKg: set.weightKg, reps: $0, targetRPE: rpe) }
            },
            reasons: [reason]
        )
    }

    static func hold(from last: ExerciseExposure, settings: ProgressionSettings) -> ExerciseTarget? {
        guard isUsable(last) else { return nil }
        let rpe = settings.scheme.targetRPE
        if last.sets.contains(where: { $0.kind == .failure || ($0.rpe ?? 0) > rpe }) {
            return repeatSets(from: last, rpe: rpe, reason: .repeatAfterHighEffort)
        }
        let minimumRPE: Double
        switch settings.scheme {
        case .repCycle, .rpeBased: minimumRPE = LoadPrescription.minimumReliableRPE
        default: minimumRPE = 1
        }
        if last.sets.contains(where: { ($0.rpe ?? 0) < minimumRPE || $0.rpe?.isFinite == false }) {
            return repeatSets(from: last, rpe: rpe, reason: .repeatWithoutEffort)
        }
        return nil
    }

    static func isOversizedLoadStep(
        _ target: ExerciseTarget, from last: ExerciseExposure, scheme: ProgressionScheme
    ) -> Bool {
        let weight = last.workingWeightKg
        guard weight > 0, let proposed = target.sets.first?.weightKg else { return false }
        let limit: Double
        if case .repCycle = scheme { limit = 0.10 } else { limit = 0.05 }
        return proposed - weight > weight * limit + 0.0001
    }

    private static func choice(
        _ strategy: Strategy, scheme: ProgressionScheme, from exposure: ExerciseExposure,
        settings: ProgressionSettings
    ) -> Choice {
        var updated = settings
        updated.scheme = scheme
        updated.requiresLoggedEffort = true
        let target = ProgressionTargets.next(history: [exposure], settings: updated)
        return Choice(strategy: strategy, settings: updated, target: target)
    }
}
