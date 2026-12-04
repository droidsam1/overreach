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

    /// `target` with the week's sets (at least one, extra sets repeat the last one) and RPE offset. A set whose RPE
    /// changes gets the load that allows its reps at the new RPE (`LoadPrescription.fractionOfOneRepMax`, evidence
    /// `rir-based-rpe`), rounded to `incrementKg`; a lowered load is never rounded up to the old one nor a raised
    /// load down below it. Sets without a load (bodyweight) and sets whose RPE is clamped stay. When the weight
    /// is assistance (`loadIsAssistance`) it stays too: less of it is harder, and scaling it would need body mass
    /// (ADR-0053). The plan's reason comes first.
    public static func applied(
        _ adjustment: TrainingBlock.WeekAdjustment, week: Int, to target: ExerciseTarget, incrementKg: Double = 0,
        loadIsAssistance: Bool = false
    ) -> ExerciseTarget {
        guard let last = target.sets.last else { return target }
        let multiplier = adjustment.setsMultiplier ?? 1
        let count = max(1, Int((Double(target.sets.count) * multiplier).rounded()))
        let offset = adjustment.rpeOffset ?? 0
        let sets = (0..<count).map { index in
            let planned = index < target.sets.count ? target.sets[index] : last
            let rpe = min(rpeRange.upperBound, max(rpeRange.lowerBound, planned.targetRPE + offset))
            let weight = planned.weightKg.map {
                loadIsAssistance ? $0
                    : rescaled($0, reps: planned.reps, from: planned.targetRPE, to: rpe, incrementKg: incrementKg)
            }
            return PlannedSet(weightKg: weight, reps: planned.reps, targetRPE: rpe)
        }
        guard count != target.sets.count || offset != 0 else { return target }
        return ExerciseTarget(
            sets: sets, reasons: [.plannedWeek(week: week, sets: count, rpeOffset: offset)] + target.reasons
        )
    }

    private static func rescaled(
        _ weight: Double, reps: Int, from old: Double, to new: Double, incrementKg: Double
    ) -> Double {
        guard weight > 0, new != old,
              let before = LoadPrescription.fractionOfOneRepMax(reps: reps, rpe: old),
              let after = LoadPrescription.fractionOfOneRepMax(reps: reps, rpe: new), before > 0 else { return weight }
        let scaled = LoadPrescription.round(weight * after / before, toIncrement: incrementKg)
        return new > old ? max(weight, scaled) : min(weight, scaled)
    }
}
