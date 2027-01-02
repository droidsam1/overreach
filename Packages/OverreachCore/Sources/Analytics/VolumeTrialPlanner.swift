import Domain
import Foundation

/// Builds a bounded, user-selected trial using the same week projection and variants as workouts.
public enum VolumeTrialPlanner {
    public struct Week: Sendable {
        public let number: Int
        public let before: MuscleBalance.SessionVolume
        public let after: MuscleBalance.SessionVolume
    }

    public struct Preview: Sendable {
        public let trial: VolumeTrial
        public let weeks: [Week]
        public let end: CalendarDay
        public let block: TrainingBlock
        public let maintenance: StrengthMaintenanceIntent?
    }

    // The inputs mirror the plan projection and the explicit user selection.
    // swiftlint:disable:next function_parameter_count
    public static func preview(
        block: TrainingBlock, routines: [Routine], exercises: [UUID: Exercise],
        settings: [UUID: ProgressionSettings], maintenance: StrengthMaintenanceIntent?,
        routineID: UUID, exerciseID: UUID, delta: Int, weeks: ClosedRange<Int>,
        today: CalendarDay, calendar: Calendar, sessions: [StrengthSession] = []
    ) -> Preview? {
        guard block.isDeclared, delta == -1 || delta == 1, weeks.lowerBound >= 1,
              weeks.upperBound <= 52, weeks.count <= 4,
              let length = block.plannedWeeks, weeks.upperBound <= length,
              let routine = routines.first(where: { $0.id == routineID }),
              routine.effectiveKind == .strength, routine.holds.isEmpty,
              routine.exerciseIDs.contains(exerciseID),
              routine.prescription(for: exerciseID) != nil || settings[exerciseID] != nil,
              let exercise = exercises[exerciseID],
              supportsTrial(exercise),
              !block.weekAdjustments.contains(where: { weeks.contains($0.week) }),
              block.routineIDs.filter({ $0 == routineID }).count == 1,
              supportsRotation(block, routines: routines, exercises: exercises, settings: settings)
        else { return nil }
        let start = block.start.adding(days: (weeks.lowerBound - 1) * 7, calendar: calendar)
        let end = block.start.adding(days: (weeks.upperBound - 1) * 7 + 6, calendar: calendar)
        guard start >= today else { return nil }
        if let maintenance {
            guard maintenance.isValid, maintenance.end < start || maintenance.start > end else { return nil }
        }
        guard let variant = makeVariant(routine: routine, exercise: exercise, settings: settings, delta: delta)
        else { return nil }
        // The logger can hold a shorter target after a partial exposure. A guarded
        // variant would be ignored in that case, so the configured-volume preview is invalid.
        let resolved = RoutineExerciseTargets.resolve(
            exercise, sessions: sessions, stored: settings[exerciseID],
            context: .init(routine: routine, focus: routine.focus)
        )
        guard resolved.sets.count == variant.exercises.first?.expectedWorkingSets else { return nil }
        var changed = block
        var entries: [VolumeTrial.Entry] = []
        var rows: [Week] = []
        for week in weeks {
            guard occursOnce(routineID, in: block, week: week) else { return nil }
            let day = block.start.adding(days: (week - 1) * 7, calendar: calendar)
            let context = MuscleBalance.WeekProjectionContext(week: week, day: day)
            guard let before = MuscleBalance.weekProjection(
                block: block, context: context, routines: routines, exercises: exercises, exerciseSettings: settings
            )?.weekly, !before.hasUnmappedSets,
                  before.ambiguousMuscles.isDisjoint(with: exercise.primaryMuscles.union(exercise.secondaryMuscles))
            else { return nil }
            changed.weekAdjustments.append(.init(week: week, routineVariants: [variant]))
            guard let after = MuscleBalance.weekProjection(
                block: changed, context: context, routines: routines, exercises: exercises, exerciseSettings: settings
            )?.weekly, after.workingSets == before.workingSets + Double(delta) else { return nil }
            entries.append(.init(week: week, variant: variant))
            rows.append(.init(number: week, before: before, after: after))
        }
        let trial = VolumeTrial(blockStart: block.start, entries: entries)
        return .init(trial: trial, weeks: rows, end: end, block: block, maintenance: maintenance)
    }

    private static func makeVariant(
        routine: Routine, exercise: Exercise, settings: [UUID: ProgressionSettings], delta: Int
    ) -> TrainingBlock.RoutineVariant? {
        let config = ProgressionTargets.settings(
            for: exercise, stored: settings[exercise.id], focus: settings[exercise.id]?.focus ?? routine.focus,
            prescription: routine.prescription(for: exercise.id)
        )
        guard (1...20).contains(config.scheme.sets),
              (1...20).contains(config.scheme.sets + delta) else { return nil }
        return .init(routineID: routine.id, reason: .volumeExperiment, exercises: [
            .init(exerciseID: exercise.id, workingSets: config.scheme.sets + delta,
                  expectedWorkingSets: config.scheme.sets),
        ])
    }

    private static func supportsRotation(
        _ block: TrainingBlock, routines: [Routine], exercises: [UUID: Exercise],
        settings: [UUID: ProgressionSettings]
    ) -> Bool {
        block.routineIDs.allSatisfy { id in
            guard let routine = routines.first(where: { $0.id == id }) else { return false }
            return MuscleSetPreview.supportsRoutine(routine, exercises: exercises, settings: settings)
        }
    }

    private static func supportsTrial(_ exercise: Exercise) -> Bool {
        guard !exercise.needsMuscleMapping, !exercise.primaryMuscles.isEmpty,
              exercise.primaryMuscles.union(exercise.secondaryMuscles).allSatisfy({ !$0.isLegacyAggregate }),
              let profile = exercise.effectiveProgressionProfile else { return false }
        return profile != .isometric && profile != .power && profile != .conditioning
    }

    private static func occursOnce(_ routineID: UUID, in block: TrainingBlock, week: Int) -> Bool {
        let count = block.plannedSessionsPerWeek
        let rotation = block.routineIDs
        guard !rotation.isEmpty else { return false }
        let offset = ((week - 1) % rotation.count) * (count % rotation.count) % rotation.count
        let ordered = Array(rotation[offset...]) + Array(rotation[..<offset])
        let extra = (ordered.firstIndex(of: routineID) ?? Int.max) < count % rotation.count ? 1 : 0
        return count / rotation.count + extra == 1
    }

    /// Reject stale plans and overlapping changes inside the profile transaction.
    public static func apply(
        _ preview: Preview, to profile: inout AthleteProfile, today: CalendarDay, calendar: Calendar
    ) throws {
        guard profile.strengthMaintenance == preview.maintenance,
              PlanSchedule.runningBlock(profile.declaredBlocks, today: today, calendar: calendar) == preview.block,
              profile.declaredBlocks.filter({ $0.isDeclared && $0.start == preview.block.start }).count == 1,
              PlanSchedule.effectiveEnd(of: preview.block, among: profile.declaredBlocks, calendar: calendar)
                .map({ preview.end <= $0 }) == true,
              let index = profile.declaredBlocks.firstIndex(of: preview.block),
              preview.trial.entries.allSatisfy({
                  preview.trial.blockStart.adding(days: ($0.week - 1) * 7, calendar: calendar) >= today
              }),
              profile.volumeTrial?.installed(in: profile.declaredBlocks, on: today, calendar: calendar) != true
        else { throw Conflict.changed }
        for entry in preview.trial.entries {
            let adjustment = TrainingBlock.WeekAdjustment(week: entry.week, routineVariants: [entry.variant])
            profile.declaredBlocks[index].weekAdjustments.append(adjustment)
        }
        profile.volumeTrial = preview.trial
    }

    public enum Conflict: Error { case changed }
}
