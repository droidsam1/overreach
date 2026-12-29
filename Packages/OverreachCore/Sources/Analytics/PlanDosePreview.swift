import Domain
import Foundation

/// A comparison of the existing rotation at two target cadences. No routine is edited or work redistributed.
public struct PlanDosePreview: Hashable, Sendable {
    public let before: MuscleBalance.Input?
    public let after: MuscleBalance.Input?
    public let unknowns: Set<Unknown>
    public let hasOptionalSessions: Bool
    public let hasHighSessionVolume: Bool
    public let selectedWeek: Int?
    public let baseWeeklySets: Double?

    public enum Unknown: Hashable, Sendable {
        case routines, exercises, settings, weekOverrides
    }

    public var reducesDose: Bool? {
        guard let before, let after else { return nil }
        return after.weekly.workingSets < before.weekly.workingSets
    }

    public static func fewerSessions(
        to perWeek: Int, block: TrainingBlock, routines: [Routine], exercises: [UUID: Exercise],
        exerciseSettings: [UUID: ProgressionSettings]?, evaluationDay: CalendarDay? = nil,
        maintenance: StrengthMaintenanceIntent? = nil, calendar: Calendar = .current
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
        let hasOverrides = !block.weekAdjustments.isEmpty
        let day = evaluationDay.map { max(block.start, $0) }
        let week = day.map {
            max(1, (calendar.dateComponents(
                [.day], from: block.start.startDate(in: calendar), to: $0.startDate(in: calendar)
            ).day ?? 0) / 7 + 1)
        }
        let selectedWeek = (hasOverrides || maintenance != nil)
            ? week.map { min($0, max(1, block.plannedWeeks ?? $0)) } : nil
        if rotation.contains(where: { !$0.holds.isEmpty }) || (hasOverrides && selectedWeek == nil) {
            unknowns.insert(.weekOverrides)
        }
        var changed = block
        changed.sessionsPerWeek = perWeek
        func project(_ plan: TrainingBlock) -> MuscleBalance.Input? {
            guard unknowns.isEmpty else { return nil }
            if let selectedWeek, let day {
                let weekDay = block.start.adding(days: (selectedWeek - 1) * 7, calendar: calendar)
                return MuscleBalance.weekProjection(
                    block: plan, context: .init(week: selectedWeek,
                        day: day > weekDay && week == selectedWeek ? day : weekDay, maintenance: maintenance),
                    routines: routines, exercises: exercises, exerciseSettings: exerciseSettings ?? [:]
                )
            }
            return MuscleBalance.projection(
                block: plan, routines: routines, exercises: exercises, exerciseSettings: exerciseSettings ?? [:],
                maintenance: maintenance
            )
        }
        let before = project(block)
        let after = project(changed)
        if before == nil || after == nil, unknowns.isEmpty { unknowns.insert(.routines) }
        let highSession = after.map {
            MuscleBalance.findings(input: $0, goal: .general, block: changed).contains { $0.rule == .highSessionVolume }
        } ?? false
        let baseWeeklySets = selectedWeek != nil && unknowns.isEmpty ? MuscleBalance.projection(
            block: block, routines: routines, exercises: exercises, exerciseSettings: exerciseSettings ?? [:]
        )?.weekly.workingSets : nil
        return Self(
            before: before, after: after, unknowns: unknowns,
            hasOptionalSessions: !block.optionalRoutineIDs.isEmpty
                || block.requiredSessionsPerWeek < block.plannedSessionsPerWeek
                || (block.maxSessionsPerWeek ?? block.plannedSessionsPerWeek) > block.plannedSessionsPerWeek,
            hasHighSessionVolume: highSession, selectedWeek: selectedWeek, baseWeeklySets: baseWeeklySets
        )
    }
}
