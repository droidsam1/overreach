import Analytics
import Domain
import Foundation

extension TrainingRecordLoader.Snapshot {
    /// One shared relative-duration answer for Recovery and Today, from the existing source read.
    /// Use merged sleep origins so a provider change cannot be hidden by choosing only Garmin rows.
    public func sleepDurationChange(
        now: Date, calendar: Calendar = .current
    ) -> SleepDurationChange.Finding? {
        guard !metrics.failed else { return nil }
        // Merging normally keeps the first provider row. Do not let that hide conflicting duplicate Garmin nights.
        let start = CalendarDay(now, calendar: calendar).adding(days: -34, calendar: calendar)
        let originals = metricsBySource.filter { $0.day >= start && $0.sleepOrigin == .garmin }
        let grouped = Dictionary(grouping: originals, by: \.day)
        guard grouped.values.allSatisfy({ rows in
            guard let first = rows.first else { return true }
            return rows.allSatisfy {
                $0.sleepSeconds == first.sleepSeconds && $0.sleepStart == first.sleepStart
                    && $0.sleepEnd == first.sleepEnd
            }
        }) else { return nil }
        return SleepDurationChange.finding(
            history: metrics.value, today: CalendarDay(now, calendar: calendar), now: now, calendar: calendar
        )
    }
}
