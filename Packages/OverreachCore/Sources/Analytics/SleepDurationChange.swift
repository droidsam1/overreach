import Domain
import Foundation

/// A recent reduction in recorded sleep duration compared with the preceding four weeks.
/// This descriptive, source-gated heuristic does not change readiness or imply sleep debt.
public enum SleepDurationChange {
    public struct Settings: Hashable, Sendable {
        public var recentDays: Int
        public var baselineDays: Int
        public var minimumRecentNights: Int
        public var minimumBaselineNights: Int
        public var minimumReductionSeconds: Double
        public var maximumSleepHours: Double
        public var maximumLatestAgeSeconds: TimeInterval

        public init(
            recentDays: Int = 7, baselineDays: Int = 28, minimumRecentNights: Int = 4,
            minimumBaselineNights: Int = 14, minimumReductionSeconds: Double = 3_600,
            maximumSleepHours: Double = ReadinessRules.Settings().maximumSleepHours,
            maximumLatestAgeSeconds: TimeInterval = 2 * 24 * 3_600
        ) {
            self.recentDays = recentDays
            self.baselineDays = baselineDays
            self.minimumRecentNights = minimumRecentNights
            self.minimumBaselineNights = minimumBaselineNights
            self.minimumReductionSeconds = minimumReductionSeconds
            self.maximumSleepHours = maximumSleepHours
            self.maximumLatestAgeSeconds = maximumLatestAgeSeconds
        }

        fileprivate var isValid: Bool {
            recentDays > 0 && baselineDays > 0 && minimumRecentNights > 0 && minimumBaselineNights > 0
                && minimumReductionSeconds.isFinite && minimumReductionSeconds >= 0
                && maximumSleepHours.isFinite && maximumSleepHours > 0
                && maximumLatestAgeSeconds.isFinite && maximumLatestAgeSeconds >= 0
        }
    }

    public struct Window: Hashable, Sendable {
        public let startDay: CalendarDay
        public let endDay: CalendarDay
        public let nightsWithData: Int
        public let medianSeconds: Double
    }

    public struct Finding: Hashable, Sendable {
        public let recentWindow: Window
        public let baselineWindow: Window
        public let reductionSeconds: Double
        public let source: DataSourceKind
        public let evidence: EvidenceReference
    }

    /// Intervention findings support individualized schedule review; the 60-minute comparison is a heuristic.
    public static let evidence = EvidenceReference(key: "sleep-opportunity-after-shorter-week", level: .heuristic)

    /// HealthKit's aggregate provenance cannot currently distinguish devices or sleep protocols, so this finding
    /// only compares Garmin's consistently defined nightly values. A source change or malformed night suppresses it.
    public static func finding(
        history: [DailyMetrics], today: CalendarDay, now: Date = .now,
        settings: Settings = Settings(), calendar: Calendar = .current
    ) -> Finding? {
        guard settings.isValid else { return nil }

        let recentStart = today.adding(days: -(settings.recentDays - 1), calendar: calendar)
        let baselineEnd = today.adding(days: -settings.recentDays, calendar: calendar)
        let baselineStart = baselineEnd.adding(days: -(settings.baselineDays - 1), calendar: calendar)
        let relevantStart = baselineStart
        let relevantEnd = today

        var recordsByDay: [CalendarDay: [DailyMetrics]] = [:]
        for metrics in history where metrics.day >= relevantStart && metrics.day <= relevantEnd {
            if metrics.sleepSeconds != nil {
                recordsByDay[metrics.day, default: []].append(metrics)
            }
        }

        var validByDay: [CalendarDay: ValidNight] = [:]
        var source: DataSourceKind?
        for (day, records) in recordsByDay {
            let nights = records.compactMap {
                validNight($0, day: day, now: now, maximumHours: settings.maximumSleepHours, calendar: calendar)
            }
            guard nights.count == records.count, let first = nights.first,
                  nights.allSatisfy({ $0 == first }) else { return nil }
            guard first.source == .garmin else { return nil }
            if let source, source != first.source { return nil }
            source = first.source
            validByDay[day] = first
        }

        let orderedIntervals = validByDay.values.sorted { $0.start < $1.start }
        for pair in zip(orderedIntervals, orderedIntervals.dropFirst()) where pair.0.end > pair.1.start {
            return nil
        }

        let recent = validByDay.filter { $0.key >= recentStart && $0.key <= today }
            .values.map(\.durationSeconds)
        let baseline = validByDay.filter { $0.key >= baselineStart && $0.key <= baselineEnd }
            .values.map(\.durationSeconds)
        guard recent.count >= settings.minimumRecentNights, baseline.count >= settings.minimumBaselineNights,
              let latest = validByDay.values.max(by: { $0.end < $1.end }),
              now.timeIntervalSince(latest.end) <= settings.maximumLatestAgeSeconds else { return nil }

        let recentMedian = median(recent)
        let baselineMedian = median(baseline)
        let reduction = baselineMedian - recentMedian
        guard reduction >= settings.minimumReductionSeconds, let source else { return nil }

        return Finding(
            recentWindow: Window(
                startDay: recentStart, endDay: today, nightsWithData: recent.count, medianSeconds: recentMedian
            ),
            baselineWindow: Window(
                startDay: baselineStart, endDay: baselineEnd, nightsWithData: baseline.count,
                medianSeconds: baselineMedian
            ),
            reductionSeconds: reduction, source: source, evidence: evidence
        )
    }

    private struct ValidNight: Equatable {
        let durationSeconds: Double
        let start: Date
        let end: Date
        let source: DataSourceKind
    }

    private static func validNight(
        _ metrics: DailyMetrics, day: CalendarDay, now: Date, maximumHours: Double, calendar: Calendar
    ) -> ValidNight? {
        guard let duration = metrics.sleepSeconds, duration.isFinite, duration > 0,
              duration / 3_600 <= maximumHours, let interval = metrics.sleepInterval,
              interval.upperBound <= now, interval.upperBound.timeIntervalSince(interval.lowerBound) >= duration,
              CalendarDay(interval.upperBound, calendar: calendar) == day,
              let source = metrics.sleepOrigin else { return nil }
        return ValidNight(
            durationSeconds: duration, start: interval.lowerBound, end: interval.upperBound, source: source
        )
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}
