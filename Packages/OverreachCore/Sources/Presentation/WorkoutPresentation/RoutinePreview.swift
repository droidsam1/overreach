import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// The two prepared versions of a routine awaiting the athlete's choice.
public struct RoutinePreview: Identifiable {
    public var id: UUID { routine.id }
    public var name: String { routine.name }
    public let reason: String
    public var guidance: String? {
        guard case .returnAfterBreak = adjustment else { return nil }
        let evidence = StrengthReturnOption.evidence
        return L10n.format("A starting option, not a validated return protocol. Adjust to how you feel. ({1})",
                           evidence.level.displayName)
    }
    public let original: [ExerciseRow]
    public let adapted: [ExerciseRow]

    let routine: Routine
    let originalDrafts: [DraftExercise]
    let adaptedDrafts: [DraftExercise]
    let adjustment: WorkoutDose
    let rotationRPECap: Double?
    let rotationCap: RotationAdjustment.Outcome?
    let startsFromRotationHistory: Bool

    public struct ExerciseRow: Identifiable {
        public let id: UUID
        public let name: String
        public let sets: [String]
    }

    static func row(
        for exercise: DraftExercise, format: Format
    ) -> ExerciseRow {
        let sets = exercise.workingSets.enumerated().map { index, set in
            var values: [String] = []
            if let weight = set.weightKg { values.append(format.weight(weight)) }
            if let reps = set.reps { values.append(L10n.format("{1} reps", reps)) }
            if let seconds = set.durationSeconds { values.append(L10n.format("{1} s", seconds)) }
            if let meters = set.distanceMeters { values.append(L10n.format("{1} m", meters)) }
            if exercise.target.sets.indices.contains(index) {
                values.append(exercise.effortScale.text(rpe: exercise.target.sets[index].targetRPE, format: format))
            }
            return values.isEmpty ? L10n.text("Log during workout") : values.joined(separator: " · ")
        }
        // Group consecutive equal prescriptions while retaining the workout's set order.
        var groups: [(count: Int, text: String)] = []
        for set in sets {
            if let lastIndex = groups.indices.last, groups[lastIndex].text == set {
                groups[lastIndex].count += 1
            } else {
                groups.append((1, set))
            }
        }
        return ExerciseRow(
            id: exercise.exercise.id, name: exercise.name,
            sets: groups.map { L10n.format("{1} × {2}", $0.count, $0.text) }
        )
    }
}

/// The dose selected at start. The draft keeps this snapshot when the plan or calendar changes.
enum WorkoutDose: Codable {
    case original
    case reactiveDeload(stressAware: Bool)
    case plannedWeek(Int, TrainingBlock.WeekAdjustment)
    case variant(TrainingBlock.RoutineVariant)
    case returnAfterBreak(daysOff: Int)

    var deload: DeloadPlan? {
        guard case let .reactiveDeload(stressAware) = self else { return nil }
        return stressAware ? .stressAware : .standard
    }

    var isAdaptedRoutine: Bool {
        switch self {
        case .variant, .returnAfterBreak: true
        default: false
        }
    }

    var isReduced: Bool {
        if case let .plannedWeek(_, adjustment) = self {
            return (adjustment.setsMultiplier ?? 1) < 1 || (adjustment.rpeOffset ?? 0) < 0
        }
        return deload != nil || isAdaptedRoutine
    }

    func exerciseOverride(for exerciseID: UUID) -> TrainingBlock.ExerciseOverride? {
        guard case let .variant(variant) = self else { return nil }
        return variant.exercises.first { $0.exerciseID == exerciseID }
    }

    var reason: String? {
        switch self {
        case let .variant(variant):
            switch variant.reason {
            case .deload: L10n.text("Your plan calls for a lighter workout this week.")
            case .returnAfterDeload: L10n.text("Your plan adjusts your first workouts after a deload.")
            case .returnAfterBreak: L10n.text("Your plan adjusts your first workouts after a break.")
            }
        case let .returnAfterBreak(daysOff):
            L10n.format("{1} days since your last session. This workout aims for one more rep in reserve.", daysOff)
        default:
            nil
        }
    }

    func applied(
        to target: ExerciseTarget, exerciseID: UUID, incrementKg: Double, loadIsAssistance: Bool
    ) -> ExerciseTarget {
        switch self {
        case .original:
            target
        case .reactiveDeload:
            deload?.applied(to: target, incrementKg: incrementKg, loadIsAssistance: loadIsAssistance) ?? target
        case let .plannedWeek(week, adjustment):
            PlanWeekAdjustment.applied(adjustment, week: week, to: target, incrementKg: incrementKg,
                                       loadIsAssistance: loadIsAssistance)
        case .variant:
            AdaptedRoutineTargets.applied(exerciseOverride(for: exerciseID), to: target,
                                          incrementKg: incrementKg, loadIsAssistance: loadIsAssistance)
        case .returnAfterBreak:
            PlanWeekAdjustment.applied(.init(week: 1, rpeOffset: -1), week: 1, to: target,
                                       incrementKg: incrementKg, loadIsAssistance: loadIsAssistance)
        }
    }
}
