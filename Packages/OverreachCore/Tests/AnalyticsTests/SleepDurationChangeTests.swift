@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Relative sleep duration change")
struct SleepDurationChangeTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 21)

    private func night(_ daysAgo: Int, hours: Double, source: DataSourceKind = .garmin) -> DailyMetrics {
        let day = today.adding(days: -daysAgo, calendar: calendar)
        let end = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: day.startDate(in: calendar))
            ?? day.startDate(in: calendar)
        let seconds = hours * 3_600
        var metrics = DailyMetrics(day: day, sources: [source])
        metrics.sleepSeconds = seconds
        metrics.sleepSource = source
        metrics.sleepEnd = end
        metrics.sleepStart = end.addingTimeInterval(-max(seconds, 9 * 3_600))
        return metrics
    }

    private func week(recentHours: Double = 7, baselineHours: Double = 8) -> [DailyMetrics] {
        (0..<7).map { night($0, hours: recentHours) } + (7..<35).map { night($0, hours: baselineHours) }
    }

    private func finding(
        _ history: [DailyMetrics], now: Date? = nil, settings: SleepDurationChange.Settings = .init()
    ) -> SleepDurationChange.Finding? {
        let evaluationTime = now ?? calendar.date(
            bySettingHour: 12, minute: 0, second: 0, of: today.startDate(in: calendar)
        ) ?? today.startDate(in: calendar)
        return SleepDurationChange.finding(
            history: history, today: today, now: evaluationTime, settings: settings, calendar: calendar
        )
    }

    @Test func usualEightAndRecentSevenHoursReportsCoverageAndMedians() throws {
        let result = try #require(finding(week()))
        #expect(result.recentWindow.nightsWithData == 7)
        #expect(result.baselineWindow.nightsWithData == 28)
        #expect(result.recentWindow.medianSeconds == 7 * 3_600)
        #expect(result.baselineWindow.medianSeconds == 8 * 3_600)
        #expect(result.reductionSeconds == 3_600)
        #expect(result.evidence.key == "sleep-opportunity-after-shorter-week")
    }

    @Test func requiresFourRecentAndFourteenBaselineNights() {
        let enough = week().filter { metrics in
            metrics.day >= today.adding(days: -3, calendar: calendar)
                || metrics.day <= today.adding(days: -21, calendar: calendar)
        }
        #expect(finding(enough) != nil)
        #expect(finding(Array(enough.dropFirst())) == nil)
    }

    @Test func stableSleepAndSubThresholdReductionDoNotTrigger() {
        #expect(finding(week(recentHours: 6.67, baselineHours: 6.67)) == nil)
        #expect(finding(week(recentHours: 7.1, baselineHours: 8)) == nil)
    }

    @Test func shortOneNightDoesNotTriggerWithoutWeeklyMedianDrop() {
        var history = week(recentHours: 8, baselineHours: 8)
        history[0].sleepSeconds = 5 * 3_600
        #expect(finding(history) == nil)
    }

    @Test func suppressesSparseStaleOpenUnknownOrMixedSourceData() {
        var sparse = week()
        sparse.removeAll { $0.day >= today.adding(days: -6, calendar: calendar) }
        #expect(finding(sparse) == nil)

        #expect(finding(week(), now: Date(timeIntervalSince1970: 2_000_000_000)) == nil)

        var open = week()
        open[0].sleepStart = nil
        #expect(finding(open) == nil)

        var unknown = week()
        unknown[0].sleepSource = nil
        unknown[0].sources = []
        #expect(finding(unknown) == nil)

        var mixed = week()
        mixed[0].sleepSource = .appleHealth
        mixed[0].sources = [.appleHealth]
        #expect(finding(mixed) == nil)

        let healthOnly = week().map { metrics -> DailyMetrics in
            var updated = metrics
            updated.sleepSource = .appleHealth
            updated.sources = [.appleHealth]
            return updated
        }
        #expect(finding(healthOnly) == nil)
    }

    @Test func suppressesInconsistentDurationAndConflictingDuplicates() {
        var tooLong = week()
        tooLong[0].sleepSeconds = 10 * 3_600
        tooLong[0].sleepStart = (tooLong[0].sleepEnd ?? today.startDate(in: calendar))
            .addingTimeInterval(-9 * 3_600)
        #expect(finding(tooLong) == nil)

        var overRecoveryCap = week()
        overRecoveryCap[0].sleepSeconds = 19 * 3_600
        overRecoveryCap[0].sleepStart = (overRecoveryCap[0].sleepEnd ?? today.startDate(in: calendar))
            .addingTimeInterval(-20 * 3_600)
        #expect(finding(overRecoveryCap) == nil)

        var conflict = week()
        conflict.append(night(0, hours: 6))
        #expect(finding(conflict) == nil)
    }

    @Test func allowsLongShiftIntervalsWhenDurationFitsAndClosed() throws {
        var history = week()
        for index in history.indices {
            let end = history[index].sleepEnd ?? history[index].day.startDate(in: calendar)
            history[index].sleepStart = end.addingTimeInterval(-23 * 3_600)
        }
        #expect(try #require(finding(history)).reductionSeconds == 3_600)
    }

    @Test func suppressesOverlappingNightIntervals() {
        var history = week()
        history[0].sleepStart = (history[1].sleepEnd ?? history[1].day.startDate(in: calendar))
            .addingTimeInterval(-3_600)
        #expect(finding(history) == nil)
    }

    @Test func rejectsFutureIntervalsAndAcceptsLatestNightExactlyAtAgeLimit() {
        var future = week()
        future[0].sleepEnd = calendar.date(
            byAdding: .hour, value: 8,
            to: future[0].sleepEnd ?? future[0].day.startDate(in: calendar)
        )
        #expect(finding(future) == nil)

        let latest = week()[0].sleepEnd ?? today.startDate(in: calendar)
        let now = latest.addingTimeInterval(2 * 24 * 3_600)
        #expect(finding(week(), now: now) != nil)
    }

    @Test func countsCalendarDaysAcrossDaylightSavingTransition() throws {
        var madrid = Calendar(identifier: .gregorian)
        madrid.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .gmt
        let transitionDay = CalendarDay(year: 2026, month: 3, day: 29)
        func make(_ daysAgo: Int, hours: Double) -> DailyMetrics {
            let day = transitionDay.adding(days: -daysAgo, calendar: madrid)
            let end = madrid.date(bySettingHour: 8, minute: 0, second: 0, of: day.startDate(in: madrid))
                ?? day.startDate(in: madrid)
            var metrics = DailyMetrics(day: day, sources: [.garmin])
            metrics.sleepSeconds = hours * 3_600
            metrics.sleepSource = .garmin
            metrics.sleepEnd = end
            metrics.sleepStart = end.addingTimeInterval(-max(hours * 3_600, 9 * 3_600))
            return metrics
        }
        let history = (0..<7).map { make($0, hours: 7) } + (7..<35).map { make($0, hours: 8) }
        let now = madrid.date(
            bySettingHour: 12, minute: 0, second: 0, of: transitionDay.startDate(in: madrid)
        ) ?? transitionDay.startDate(in: madrid)
        let result = try #require(SleepDurationChange.finding(
            history: history, today: transitionDay, now: now, calendar: madrid
        ))
        #expect(result.recentWindow.nightsWithData == 7)
        #expect(result.baselineWindow.nightsWithData == 28)
    }
}
