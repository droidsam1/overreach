import Domain
import Foundation

/// A comparison of the existing rotation at two target cadences. No routine is edited or work redistributed.
public struct PlanDosePreview: Hashable, Sendable {
    public let before: MuscleBalance.Input?
    public let after: MuscleBalance.Input?
    public let unknowns: Set<Unknown>
    public let hasOptionalSessions: Bool
    public let hasHighSessionVolume: Bool

    public enum Unknown: Hashable, Sendable {
        case routines, exercises, settings, weekOverrides
    }

    public var reducesDose: Bool? {
        guard let before, let after else { return nil }
        return after.weekly.workingSets < before.weekly.workingSets
    }

    public static func fewerSessions(
        to perWeek: Int, block: TrainingBlock, routines: [Routine], exercises: [UUID: Exercise],
        exerciseSettings: [UUID: ProgressionSettings]?
    ) -> Self {
        let rotation = block.routineIDs.compactMap { id in routines.first { $0.id == id } }
        var unknowns: Set<Unknown> = []
        if rotation.isEmpty || rotation.count != block.routineIDs.count
            || rotation.contains(where: { $0.exerciseIDs.isEmpty || $0.effectiveKind != .strength }) {
            unknowns.insert(.routines)
        }
        let ids = rotation.flatMap(\.exerciseIDs)
        if ids.contains(where: { exercises[$0] == nil }) { unknowns.insert(.exercises) }
        if exerciseSettings == nil && rotation.contains(where: { routine in
            routine.exerciseIDs.contains { routine.prescription(for: $0) == nil }
        }) { unknowns.insert(.settings) }
        // The shared muscle projection is of the base rotation, not temporary weekly prescriptions.
        // Suppress a numeric conclusion until it can project these overrides too.
        if block.weekAdjustments.contains(where: { $0.setsMultiplier != nil || $0.routineVariants != nil })
            || rotation.contains(where: { !$0.holds.isEmpty }) {
            unknowns.insert(.weekOverrides)
        }
        var changed = block
        changed.sessionsPerWeek = perWeek
        let before = unknowns.isEmpty ? MuscleBalance.projection(
            block: block, routines: routines, exercises: exercises, exerciseSettings: exerciseSettings ?? [:]
        ) : nil
        let after = unknowns.isEmpty ? MuscleBalance.projection(
            block: changed, routines: routines, exercises: exercises, exerciseSettings: exerciseSettings ?? [:]
        ) : nil
        if before == nil || after == nil, unknowns.isEmpty { unknowns.insert(.routines) }
        let highSession = after.map {
            MuscleBalance.findings(input: $0, goal: .general, block: changed).contains { $0.rule == .highSessionVolume }
        } ?? false
        return Self(
            before: before, after: after, unknowns: unknowns,
            hasOptionalSessions: !block.optionalRoutineIDs.isEmpty
                || block.requiredSessionsPerWeek < block.plannedSessionsPerWeek
                || (block.maxSessionsPerWeek ?? block.plannedSessionsPerWeek) > block.plannedSessionsPerWeek,
            hasHighSessionVolume: highSession
        )
    }
}
