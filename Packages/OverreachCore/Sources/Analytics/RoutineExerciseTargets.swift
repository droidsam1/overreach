import Domain
import Foundation

/// One deterministic prescription path for the preview and logger, before warm-ups or editable draft IDs.
public enum RoutineExerciseTargets {
    public struct Context: Sendable {
        public let routine: Routine?
        public let focus: TrainingFocus?
        public let dose: RoutineSessionDose
        public let maximumRPE: Double?
        public let weightUnit: WeightUnit
        public let maintenanceSets: Int?
        public let scaleLightLoad: Bool

        public init(routine: Routine?, focus: TrainingFocus? = nil, dose: RoutineSessionDose = .original,
                    maximumRPE: Double? = nil, weightUnit: WeightUnit = .kilograms,
                    maintenanceSets: Int? = nil, scaleLightLoad: Bool = false) {
            self.routine = routine
            self.focus = focus
            self.dose = dose
            self.maximumRPE = maximumRPE
            self.weightUnit = weightUnit
            self.maintenanceSets = maintenanceSets
            self.scaleLightLoad = scaleLightLoad
        }
    }

    public struct SetValues: Hashable, Sendable {
        public let weightKg: Double?
        public let reps: Int?
        public let durationSeconds: Double?
        public let distanceMeters: Double?
        public let targetRPE: Double?

        public init(weightKg: Double?, reps: Int?, durationSeconds: Double? = nil,
                    distanceMeters: Double? = nil, targetRPE: Double? = nil) {
            self.weightKg = weightKg
            self.reps = reps
            self.durationSeconds = durationSeconds
            self.distanceMeters = distanceMeters
            self.targetRPE = targetRPE
        }
    }

    public struct Result: Sendable {
        public let settings: ProgressionSettings
        public let target: ExerciseTarget
        /// Non-nil for time/distance and unprescribed power exercises; empty when explicitly omitted.
        public let performanceSets: [SetValues]?
        public var isVolumeReduced = false
        public var isVolumeTrialIncrease = false

        public var sets: [SetValues] {
            performanceSets ?? target.sets.map {
                SetValues(weightKg: $0.weightKg, reps: $0.reps, targetRPE: $0.targetRPE)
            }
        }
    }

    public static func resolve(
        _ exercise: Exercise, sessions: [StrengthSession], stored: ProgressionSettings?, context: Context
    ) -> Result {
        let prescription = context.routine?.prescription(for: exercise.id)
        let settings = ProgressionTargets.settings(
            for: exercise, stored: stored, focus: stored?.focus ?? context.focus,
            prescription: prescription, weightUnit: context.weightUnit
        )
        let profile = exercise.effectiveProgressionProfile
        if profile == .isometric || profile == .conditioning {
            return performance(exercise, sessions: sessions, settings: settings, context: context)
        }
        let history = ExerciseExposure.history(of: exercise.id, in: sessions)
        let base: ExerciseTarget
        if profile == .power, stored == nil, prescription == nil {
            let previous = PerformanceProgression.latest(exerciseID: exercise.id, sessions: sessions)
            base = .init(sets: Array(repeating: .init(weightKg: previous.first?.weightKg, reps: 3,
                                                     targetRPE: settings.scheme.targetRPE), count: 3), reasons: [])
        } else {
            base = ProgressionTargets.next(history: history, settings: settings,
                                           startFromBaseline: stored == nil && prescription == nil,
                                           weightUnit: context.weightUnit)
        }
        let assisted = profile == .assistedBodyweight
        let guardedPower = profile == .power
            && context.dose.exerciseOverride(for: exercise.id)?.expectedWorkingSets != nil
        let doseTarget = guardedPower ? base : context.dose.applied(
            to: base, exerciseID: exercise.id, incrementKg: settings.incrementKg, loadIsAssistance: assisted
        )
        let held = AutomaticEffortPolicy.preservingHold(doseTarget, from: base, assisted: assisted)
        let latest = history.last { !$0.usesDifferentEquipment }
        let decision = ProgressionTargets.decisionExposure(
            history.filter { !$0.usesDifferentEquipment }, scheme: settings.scheme
        )
        let checked = AutomaticEffortPolicy.checkingFinalLoad(
            held, base: base, latest: decision, scheme: settings.scheme, assisted: assisted
        )
        let adjusted = AutomaticEffortPolicy.checkingFinalLoad(
            checked, base: base, latest: latest, scheme: settings.scheme, assisted: assisted
        )
        let recoveryTarget = capped(
            adjusted, maximumRPE: context.maximumRPE, previousLoad: latest?.workingWeightKg,
            assisted: assisted, keepReasons: context.dose.deload != nil,
            scaleLoad: context.scaleLightLoad, increment: settings.incrementKg
        )
        let maintenanceActive = context.maintenanceSets != nil
        let cappedTarget = maintenanceActive ? ExerciseTarget(sets: recoveryTarget.sets.map { set in
            var maintained = set
            if let last = latest?.workingWeightKg, let proposed = set.weightKg {
                maintained.weightKg = assisted ? max(last, proposed) : min(last, proposed)
            }
            maintained.targetRPE = min(set.targetRPE, settings.scheme.targetRPE)
            return maintained
        }, reasons: recoveryTarget.reasons.filter { !$0.claimsProgress } + [.strengthMaintenance]) : recoveryTarget
        let target = ExerciseTarget(
            sets: Array(cappedTarget.sets.prefix(
                context.maintenanceSets.map { max(1, $0) } ?? cappedTarget.sets.count
            )),
            reasons: cappedTarget.reasons
        )
        if profile == .power, stored == nil, prescription == nil {
            return power(target, settings: settings, context: context, exerciseID: exercise.id)
        }
        let change = guardedPower ? 0 : volumeChange(
            context.dose, exerciseID: exercise.id, baseCount: base.sets.count
        )
        return Result(settings: settings, target: target, performanceSets: nil,
                      isVolumeReduced: change < 0, isVolumeTrialIncrease: change > 0)
    }

    private static func volumeChange(_ dose: RoutineSessionDose, exerciseID: UUID, baseCount: Int) -> Int {
        guard case let .variant(variant) = dose, variant.reason == .volumeExperiment,
              let override = dose.exerciseOverride(for: exerciseID),
              override.expectedWorkingSets == baseCount, let count = override.workingSets,
              (1...20).contains(count) else { return 0 }
        return count - baseCount
    }

    private static func power(
        _ target: ExerciseTarget, settings: ProgressionSettings, context: Context, exerciseID: UUID
    ) -> Result {
        let hasEffort: Bool
        switch context.dose {
        case .reactiveDeload, .returnAfterBreak: hasEffort = true
        case let .plannedWeek(_, adjustment): hasEffort = adjustment.rpeOffset != nil
        default: hasEffort = context.dose.exerciseOverride(for: exerciseID)?.targetRPE != nil
        }
        let showEffort = hasEffort || context.maximumRPE != nil
        let sets = target.sets.map {
            SetValues(weightKg: $0.weightKg, reps: $0.reps, targetRPE: showEffort ? $0.targetRPE : nil)
        }
        return Result(settings: settings, target: showEffort ? target : .init(sets: [], reasons: []),
                      performanceSets: sets)
    }

    private static func performance(
        _ exercise: Exercise, sessions: [StrengthSession], settings: ProgressionSettings, context: Context
    ) -> Result {
        let previous = PerformanceProgression.latest(exerciseID: exercise.id, sessions: sessions)
        let mayProgress = !context.dose.isReduced && context.maximumRPE == nil && context.maintenanceSets == nil
        let base: [SetValues]
        if exercise.effectiveProgressionProfile == .isometric {
            base = PerformanceProgression.holds(previous: previous, mayProgress: mayProgress,
                                                 start: context.routine?.hold(for: exercise.id)).map {
                SetValues(weightKg: nil, reps: nil, durationSeconds: $0, distanceMeters: nil)
            }
        } else {
            let intervals = PerformanceProgression.intervals(previous: previous, mayProgress: mayProgress)
            base = intervals.isEmpty ? [.init(weightKg: nil, reps: nil, durationSeconds: nil, distanceMeters: nil)]
                : intervals.map {
                    SetValues(weightKg: $0.weightKg, reps: nil, durationSeconds: $0.durationSeconds,
                                   distanceMeters: $0.distanceMeters)
                }
        }
        let proposed = context.dose.exerciseOverride(for: exercise.id)
        // Set trials apply only to strength prescriptions, even if the exercise is later reclassified.
        let override = proposed?.expectedWorkingSets == nil ? proposed : nil
        let count = min(performanceCount(base.count, override: override, dose: context.dose),
                        context.maintenanceSets.map { max(1, $0) } ?? Int.max)
        let sets = base.last.map { last in (0..<count).map { base.indices.contains($0) ? base[$0] : last } } ?? []
        return Result(settings: settings, target: .init(sets: [], reasons: []), performanceSets: sets)
    }

    private static func performanceCount(
        _ base: Int, override: TrainingBlock.ExerciseOverride?, dose: RoutineSessionDose
    ) -> Int {
        if override?.omitted == true { return 0 }
        if let count = override?.workingSets { return min(20, max(1, count)) }
        let multiplier: Double
        switch dose {
        case let .plannedWeek(_, adjustment): multiplier = adjustment.setsMultiplier ?? 1
        case .reactiveDeload: multiplier = dose.deload?.setMultiplier ?? 1
        default: multiplier = 1
        }
        return max(1, Int((Double(base) * multiplier).rounded()))
    }

    private static func capped(
        _ target: ExerciseTarget, maximumRPE: Double?, previousLoad: Double?, assisted: Bool, keepReasons: Bool,
        scaleLoad: Bool, increment: Double
    ) -> ExerciseTarget {
        guard let maximumRPE else { return target }
        let sets = target.sets.map { set in
            var weight = previousLoad.map {
                assisted ? max(set.weightKg ?? $0, $0) : min(set.weightKg ?? $0, $0)
            }
            if scaleLoad, !assisted, let load = weight, set.targetRPE > maximumRPE,
               let before = LoadPrescription.fractionOfOneRepMax(reps: set.reps, rpe: set.targetRPE),
               let after = LoadPrescription.fractionOfOneRepMax(reps: set.reps, rpe: maximumRPE), before > 0 {
                weight = min(load, LoadPrescription.round(load * after / before, toIncrement: increment))
            }
            return PlannedSet(weightKg: weight, reps: set.reps, targetRPE: min(set.targetRPE, maximumRPE))
        }
        return .init(sets: sets, reasons: (keepReasons ? target.reasons : []) + [
            scaleLoad ? .lightEffortCap(maximumRPE: maximumRPE) : .rotationEffortCap(maximumRPE: maximumRPE),
        ])
    }
}
