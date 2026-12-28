import Analytics
import Domain
import Foundation

/// A first-session option after strength inactivity, distinct from a week of lighter lifting.
public enum StrengthReturnOption {
    public static let evidence = ProgressionEvidence.returnSessionDose

    public static func daysOff(
        record: TrainingRecord, profile: AthleteProfile, today: CalendarDay, calendar: Calendar = .current
    ) -> Int? {
        let yesterday = today.adding(days: -1, calendar: calendar)
        guard !record.checkIns.contains(where: { $0.isSick && $0.day >= yesterday && $0.day <= today }) else {
            return nil
        }
        // The option is one RPE below the base routine, so it would exceed a week that already reduces.
        guard RecoveryHistory.deloadInProgress(profile, on: today, calendar: calendar) == nil,
              !reducesPlannedWeek(profile, today: today, calendar: calendar) else { return nil }
        let periods = record.recoveryPeriods(profile: profile, today: today, calendar: calendar)
        guard let period = RecoveryHistory.lastLongBreak(in: periods, discipline: .strength,
                                                         before: today, calendar: calendar),
              period.end >= yesterday else { return nil }
        let days = calendar.dateComponents([.day], from: period.start.startDate(in: calendar),
                                           to: today.startDate(in: calendar)).day ?? 0
        return days + 1
    }

    private static func reducesPlannedWeek(_ profile: AthleteProfile, today: CalendarDay, calendar: Calendar) -> Bool {
        guard let planned = PlanWeekAdjustment.current(blocks: profile.declaredBlocks, today: today,
                                                       calendar: calendar) else { return false }
        return RoutineSessionDose.plannedWeek(planned.week, planned.adjustment).isReduced
    }
}
