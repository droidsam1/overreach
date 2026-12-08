import Domain
import Foundation

/// A retrospective comparison of waking Garmin RMSSD on the day of a run and the next morning.
public enum PersonalRunHRVResponse {
    public static let windowDays = 90

    public struct Finding: Equatable, Sendable {
        public let medianPercentChange: Double
        public let lowerQuartilePercentChange: Double
        public let upperQuartilePercentChange: Double
        public let count: Int
        public let evidence = EvidenceReference(key: "personal-run-hrv-response", level: .heuristic)
    }

    public struct History: Sendable {
        public let runs: [RunActivity]
        public let blockedDays: Set<CalendarDay>
        public let metrics: [DailyMetrics]
        public let checkIns: [CheckIn]

        public init(runs: [RunActivity], blockedDays: Set<CalendarDay>, metrics: [DailyMetrics], checkIns: [CheckIn]) {
            self.runs = runs
            self.blockedDays = blockedDays
            self.metrics = metrics
            self.checkIns = checkIns
        }
    }

    public static func assess(
        before today: CalendarDay, history: History, maximumHeartRate: Double?, calendar: Calendar = .current
    ) -> Finding? {
        let start = today.adding(days: -windowDays, calendar: calendar)
        let runsByDay = Dictionary(grouping: history.runs) { CalendarDay($0.startedAt, calendar: calendar) }
        let nights = Dictionary(grouping: history.metrics.filter { $0.sources == [.garmin] }, by: \.day)
        let confounds = history.blockedDays.union(history.checkIns.filter(isConfounded).map(\.day))
        var changes: [Double] = []

        for day in runsByDay.keys.sorted() where day > start && day < today {
            let previous = day.adding(days: -1, calendar: calendar)
            let next = day.adding(days: 1, calendar: calendar)
            guard next < today, runsByDay[previous] == nil, runsByDay[next] == nil,
                  !confounds.contains(previous), !confounds.contains(day), !confounds.contains(next),
                  let runs = runsByDay[day], runs.count == 1, let run = runs.first,
                  let before = nights[day], before.count == 1, let first = before.first,
                  let after = nights[next], after.count == 1, let second = after.first,
                  let change = pairedChange(run: run, before: first, after: second, maximum: maximumHeartRate,
                                            calendar: calendar) else { continue }
            changes.append(change)
        }
        guard changes.count >= 12 else { return nil }

        changes.sort()
        let lower = quantile(0.25, sorted: changes)
        let upper = quantile(0.75, sorted: changes)
        guard lower > 15 || upper < -15 else { return nil }
        return Finding(
            medianPercentChange: quantile(0.5, sorted: changes), lowerQuartilePercentChange: lower,
            upperQuartilePercentChange: upper, count: changes.count
        )
    }

    private static func pairedChange(
        run: RunActivity, before: DailyMetrics, after: DailyMetrics, maximum: Double?, calendar: Calendar
    ) -> Double? {
        let plausible = ReadinessRules.Settings().plausibleHRVMs
        guard run.source == .garmin, run.kind == .training, (1_800...2_700).contains(run.durationSeconds),
              let average = run.averageHeartRate, before.restingHeartRateOrigin == .garmin,
              let reserve = HeartRateReserve(resting: before.restingHeartRate, maximum: maximum),
              let fraction = reserve.fraction(at: average), (0.40...0.59).contains(fraction),
              let first = before.hrvRMSSDMs, plausible.contains(first),
              let second = after.hrvRMSSDMs, plausible.contains(second),
              let firstSleep = before.hrvReadingInterval(.rmssd), let secondSleep = after.hrvReadingInterval(.rmssd),
              CalendarDay(firstSleep.upperBound, calendar: calendar) == before.day,
              CalendarDay(secondSleep.upperBound, calendar: calendar) == after.day,
              let firstDuration = before.sleepSeconds, (21_600...50_400).contains(firstDuration),
              let secondDuration = after.sleepSeconds, (21_600...50_400).contains(secondDuration),
              abs(firstDuration - secondDuration) <= 3_600,
              firstSleep.upperBound <= run.startedAt else { return nil }
        let elapsed = run.elapsedSeconds ?? run.durationSeconds
        guard elapsed.isFinite, elapsed >= run.durationSeconds,
              run.startedAt.addingTimeInterval(elapsed) <= secondSleep.lowerBound else { return nil }
        return 100 * (second - first) / first
    }

    private static func isConfounded(_ checkIn: CheckIn) -> Bool {
        checkIn.isSick || checkIn.exerciseWarningSigns == true || checkIn.localizedPain != nil
            || checkIn.reportsLifeStress == true || checkIn.deviationCause?.isExplanation == true
            || (checkIn.sleepQuality ?? 5) <= 2
            || (checkIn.context?.answer == .yes && checkIn.context?.question != .stress)
    }

    private static func quantile(_ probability: Double, sorted: [Double]) -> Double {
        let index = Double(sorted.count - 1) * probability
        let lower = Int(index.rounded(.down))
        let upper = Int(index.rounded(.up))
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (index - Double(lower))
    }
}
