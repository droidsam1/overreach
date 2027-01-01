import Domain
import Foundation

/// The recovery and symptom outcomes of S11, one value a day. A series never mixes devices or protocols: only the
/// one with most days is used. Values outside the readiness rule's plausible ranges are ignored.
extension CycleContrasts {
    static func dailyObservations(
        _ record: Record, excluding excluded: Set<CalendarDay>, calendar: Calendar
    ) -> [Outcome: [Observation]] {
        let settings = ReadinessRules.Settings()
        let metrics = record.metrics.filter { !excluded.contains($0.day) }.sorted { $0.day < $1.day }
        let resting = mainSeries(metrics) { day in
            guard let source = day.restingHeartRateOrigin, let value = day.restingHeartRate,
                  settings.plausibleRestingHeartRate.contains(value) else { return nil }
            return (source.rawValue, value)
        }
        let sleep = mainSeries(metrics) { day in
            guard let source = day.sleepOrigin, let seconds = day.sleepSeconds,
                  seconds > 0, seconds <= settings.maximumSleepHours * 3_600 else { return nil }
            return (source.rawValue, seconds / 60)
        }
        // In the order the readiness rule prefers the series, which breaks a tie.
        let heartRateVariability = HRVSeriesID.all.map { series in
            daily(metrics) { day in
                guard day.hrvWindow(series.metric) == series.window, let value = day.hrv(series.metric),
                      settings.plausibleHRVMs.contains(value) else { return nil }
                return 100 * log(value)
            }
        }.enumerated().max { ($0.element.count, -$0.offset) < ($1.element.count, -$1.offset) }?.element ?? []
        let symptoms = record.logs.filter { !excluded.contains($0.day) }.sorted { $0.day < $1.day }
            .compactMap { log in log.symptoms?.maxSeverity.map { (day: log.day, value: Double($0)) } }
        let observations = { (values: [(day: CalendarDay, value: Double)]) in
            values.map { day, value in
                Observation(
                    id: "\(day.year)-\(day.month)-\(day.day)", startedAt: day.startDate(in: calendar), day: day,
                    value: value
                )
            }
        }
        return [
            .restingHeartRate: observations(resting),
            .symptomSeverity: observations(symptoms),
            .sleep: observations(sleep),
            .hrv: observations(heartRateVariability)
        ]
    }

    /// The first value of each day, in the order of `metrics`.
    private static func daily(
        _ metrics: [DailyMetrics], value: (DailyMetrics) -> Double?
    ) -> [(day: CalendarDay, value: Double)] {
        var seen: Set<CalendarDay> = []
        return metrics.compactMap { day in
            guard let found = value(day), seen.insert(day.day).inserted else { return nil }
            return (day.day, found)
        }
    }

    /// The daily values of the source with most days; the later name wins a tie, so that the choice is stable.
    private static func mainSeries(
        _ metrics: [DailyMetrics], reading: (DailyMetrics) -> (source: String, value: Double)?
    ) -> [(day: CalendarDay, value: Double)] {
        let sources = Set(metrics.compactMap { reading($0)?.source }).sorted()
        let series = sources.map { source in
            daily(metrics) { day in reading(day).flatMap { $0.source == source ? $0.value : nil } }
        }
        return series.enumerated().max {
            ($0.element.count, $0.offset) < ($1.element.count, $1.offset)
        }?.element ?? []
    }
}
