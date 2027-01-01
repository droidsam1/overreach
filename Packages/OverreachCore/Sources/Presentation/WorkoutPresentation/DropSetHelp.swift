import Domain
import Foundation
import PresentationKit

/// Optional logging help for stable, catalogued accessories.
public struct DropSetHelp: Equatable, Sendable {
    public let canMark: Bool
    public let detail: String

    public static func forExercise(_ exercise: Exercise, restricted: Bool) -> Self {
        let original = ExerciseCatalog.builtIn.first { $0.id == exercise.id }
        let known = !exercise.isCustom && original?.name == exercise.name
            && original?.equipment == exercise.equipment && original?.primaryMuscles == exercise.primaryMuscles
            && original?.secondaryMuscles == exercise.secondaryMuscles
            && original?.movementPattern == exercise.movementPattern
        guard known, original?.effectiveProgressionProfile == .isolation,
              exercise.effectiveProgressionProfile == .isolation,
              exercise.equipment == .machine || exercise.equipment == .cable,
              exercise.movementPattern == nil else {
            let detail = L10n.text(
                "Drop sets are offered only for reviewed machine or cable isolation exercises."
            )
            return Self(canMark: false, detail: detail)
        }
        guard !restricted else {
            let detail = L10n.text("Drop sets are unavailable on reduced or priority training days.")
            return Self(canMark: false, detail: detail)
        }
        let detail = L10n.text(
            "After a controlled straight set, reduce the load and log the extra bout as a drop set. "
                + "It adds volume and does not count toward straight-set progression. "
                + "Stop if form breaks down or pain occurs."
        )
        return Self(canMark: true, detail: detail)
    }
}

extension WorkoutModel {
    public func dropSetHelp(for exerciseID: UUID, setID: UUID) -> DropSetHelp? {
        guard let exercise = exercises.first(where: { $0.id == exerciseID }) else { return nil }
        let restricted = rotationRPECap != nil || usesLightLoad || exercise.isReducedDay == true
            || priorityStrengthLifts.contains(exercise.exercise.id)
        let help = DropSetHelp.forExercise(exercise.exercise, restricted: restricted)
        guard help.canMark else { return help }
        guard let index = exercise.sets.firstIndex(where: { $0.id == setID }), index > 0,
              exercise.sets[index].prescriptionIndex == nil,
              exercise.sets[..<index].contains(where: { $0.isDone && !$0.isWarmUp && $0.isDropSet != true })
        else {
            let detail = L10n.text("Add an extra set after a straight set to log a drop set.")
            return DropSetHelp(canMark: false, detail: detail)
        }
        return help
    }

    public func markDropSet(_ marked: Bool, setID: UUID, exerciseID: UUID) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }),
              !exercises[index].sets[setIndex].isWarmUp,
              !marked || dropSetHelp(for: exerciseID, setID: setID)?.canMark == true else { return }
        exercises[index].sets[setIndex].isDropSet = marked ? true : nil
    }
}
