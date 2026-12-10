import Analytics
import Domain
import Foundation

/// A first-session option after strength inactivity, distinct from a week of lighter lifting.
public enum StrengthReturnOption {
    public static let evidence = EvidenceReference(key: "return-session-dose", level: .heuristic)

    public static func daysOff(
        record: TrainingRecord, profile: AthleteProfile, today: CalendarDay, calendar: Calendar = .current
    ) -> Int? {
        let yesterday = today.adding(days: -1, calendar: calendar)
        guard !record.checkIns.contains(where: { $0.isSick && $0.day >= yesterday && $0.day <= today }) else {
            return nil
        }
        let periods = record.recoveryPeriods(profile: profile, today: today, calendar: calendar)
        guard let period = RecoveryHistory.lastLongBreak(in: periods, discipline: .strength,
                                                         before: today, calendar: calendar),
              period.end >= yesterday else { return nil }
        let days = calendar.dateComponents([.day], from: period.start.startDate(in: calendar),
                                           to: today.startDate(in: calendar)).day ?? 0
        return days + 1
    }
}
