import Domain
import Foundation

/// The dose selected at start. The draft keeps this snapshot when the plan or calendar changes.
public enum RoutineSessionDose: Hashable, Codable, Sendable {
    case original
    case reactiveDeload(stressAware: Bool)
    case plannedWeek(Int, TrainingBlock.WeekAdjustment)
    case variant(TrainingBlock.RoutineVariant)
    case returnAfterBreak(daysOff: Int)

    public var deload: DeloadPlan? {
        guard case let .reactiveDeload(stressAware) = self else { return nil }
        return stressAware ? .stressAware : .standard
    }

    public var isAdaptedRoutine: Bool {
        switch self {
        case .variant, .returnAfterBreak: true
        default: false
        }
    }

    public var isReduced: Bool {
        if case let .plannedWeek(_, adjustment) = self {
            return (adjustment.setsMultiplier ?? 1) < 1 || (adjustment.rpeOffset ?? 0) < 0
        }
        // A set trial keeps normal progression for the rest of the workout.
        if case let .variant(variant) = self, variant.reason == .volumeExperiment { return false }
        return deload != nil || isAdaptedRoutine
    }

    public func exerciseOverride(for exerciseID: UUID) -> TrainingBlock.ExerciseOverride? {
        guard case let .variant(variant) = self else { return nil }
        return variant.exercises.first { $0.exerciseID == exerciseID }
    }

    public func applied(
        to target: ExerciseTarget, exerciseID: UUID, incrementKg: Double, loadIsAssistance: Bool
    ) -> ExerciseTarget {
        switch self {
        case .original:
            return target
        case .reactiveDeload:
            return deload?.applied(to: target, incrementKg: incrementKg, loadIsAssistance: loadIsAssistance) ?? target
        case let .plannedWeek(week, adjustment):
            return PlanWeekAdjustment.applied(adjustment, week: week, to: target, incrementKg: incrementKg,
                                       loadIsAssistance: loadIsAssistance)
        case .variant:
            return AdaptedRoutineTargets.applied(exerciseOverride(for: exerciseID), to: target,
                                          incrementKg: incrementKg, loadIsAssistance: loadIsAssistance)
        case let .returnAfterBreak(daysOff):
            let adjusted = PlanWeekAdjustment.applied(.init(week: 1, rpeOffset: -1), week: 1, to: target,
                                                      incrementKg: incrementKg, loadIsAssistance: loadIsAssistance)
            return .init(sets: adjusted.sets, reasons: [.returnSession(daysOff: daysOff)])
        }
    }
}
