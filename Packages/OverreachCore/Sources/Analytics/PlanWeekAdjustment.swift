import Domain
import Foundation

/// Applies a block's planned week adjustment (`TrainingBlock.WeekAdjustment`) to the next targets. The plan chooses
/// the dose; the app keeps choosing loads from history and still autoregulates the day. Pure.
public enum PlanWeekAdjustment {
    /// Lowest and highest target RPE an adjustment can reach.
    public static let rpeRange = 5.0...10.0

    /// The running block's adjustment for the week that contains `today`, with that week's number.
    public static func current(
        blocks: [TrainingBlock], today: CalendarDay, calendar: Calendar = .current
    ) -> (week: Int, adjustment: TrainingBlock.WeekAdjustment)? {
        guard let block = PlanSchedule.runningBlock(blocks, today: today, calendar: calendar) else { return nil }
        let days = calendar.dateComponents(
            [.day], from: block.start.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? 0
        let week = days / 7 + 1
        return block.adjustment(week: week).map { (week, $0) }
    }

    /// `target` with the week's sets (at least one, extra sets repeat the last one) and RPE offset. Loads stay:
    /// the engine set them for the reps and effort. The plan's reason comes first.
    public static func applied(
        _ adjustment: TrainingBlock.WeekAdjustment, week: Int, to target: ExerciseTarget
    ) -> ExerciseTarget {
        guard let last = target.sets.last else { return target }
        let multiplier = adjustment.setsMultiplier ?? 1
        let count = max(1, Int((Double(target.sets.count) * multiplier).rounded()))
        let offset = adjustment.rpeOffset ?? 0
        let sets = (0..<count).map { index in
            let planned = index < target.sets.count ? target.sets[index] : last
            let rpe = min(rpeRange.upperBound, max(rpeRange.lowerBound, planned.targetRPE + offset))
            return PlannedSet(weightKg: planned.weightKg, reps: planned.reps, targetRPE: rpe)
        }
        guard count != target.sets.count || offset != 0 else { return target }
        return ExerciseTarget(
            sets: sets, reasons: [.plannedWeek(week: week, sets: count, rpeOffset: offset)] + target.reasons
        )
    }
}
