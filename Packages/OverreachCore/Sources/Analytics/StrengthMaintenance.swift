import Domain
import Foundation

/// Models a user-selected reduction in working sets, independent of recovery and training intensity.
public enum StrengthMaintenance {
    public static let evidence = EvidenceReference(key: "strength-maintenance-intent", level: .heuristic)

    public struct Preview: Sendable {
        public let doses: [StrengthMaintenanceDose]
        public var reasons: [Reason] { doses.isEmpty ? [] : [.roundedUpHalf] }
    }

    public enum Reason: Hashable, Sendable {
        case roundedUpHalf

        public var evidence: EvidenceReference { StrengthMaintenance.evidence }
    }

    public static func halfSets(_ sets: Int) -> Int {
        max(1, sets / 2 + sets % 2)
    }

    /// An editable example based on the normal prescription and per-exercise settings.
    public static func preview(
        routines: [Routine], settings: [UUID: ProgressionSettings], exerciseIDs: Set<UUID>,
        exercises: [UUID: Exercise] = [:]
    ) -> Preview {
        let doses: [StrengthMaintenanceDose] = routines.filter { $0.effectiveKind == .strength }.flatMap { routine in
            routine.exerciseIDs.filter(exerciseIDs.contains).compactMap { exerciseID in
                let profile = exercises[exerciseID]?.effectiveProgressionProfile
                let count: Int?
                switch profile {
                case .conditioning: return nil
                case .isometric: count = routine.hold(for: exerciseID)?.sets
                default: count = routine.prescription(for: exerciseID)?.sets ?? settings[exerciseID]?.scheme.sets
                }
                guard let sets = count, sets > 0 else { return nil }
                return StrengthMaintenanceDose(
                    routineID: routine.id, exerciseID: exerciseID, originalSets: sets, sets: halfSets(sets)
                )
            }
        }
        return Preview(doses: doses)
    }

    /// A muscle is covered only if every mapped occurrence in the supplied routines is represented in the dose.
    public static func scopedMuscles(
        doses: [StrengthMaintenanceDose], routines: [Routine], exercises: [UUID: Exercise]
    ) -> Set<MuscleGroup> {
        let byRoutine = Dictionary(grouping: doses.filter { $0.sets > 0 }, by: \.routineID)
        var covered: Set<MuscleGroup> = []
        var uncovered: Set<MuscleGroup> = []
        for routine in routines {
            let scoped = Set(byRoutine[routine.id, default: []].map(\.exerciseID))
            for exerciseID in routine.exerciseIDs {
                guard let exercise = exercises[exerciseID], !exercise.needsMuscleMapping else { return [] }
                let muscles = exercise.primaryMuscles.union(exercise.secondaryMuscles)
                if scoped.contains(exerciseID) {
                    covered.formUnion(muscles)
                } else {
                    uncovered.formUnion(muscles)
                }
            }
        }
        return covered.subtracting(uncovered).filter { !$0.isLegacyAggregate }
    }

    /// A ceiling on the already resolved prescription, including any stricter recovery adjustment.
    public static func setsCap(
        intent: StrengthMaintenanceIntent?, day: CalendarDay, routineID: UUID?, exerciseID: UUID
    ) -> Int? {
        guard let routineID, let intent, intent.contains(day) else { return nil }
        return intent.doses.first { $0.routineID == routineID && $0.exerciseID == exerciseID }?.sets
    }
}
