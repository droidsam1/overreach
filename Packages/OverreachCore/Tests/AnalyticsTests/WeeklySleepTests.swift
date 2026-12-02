@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Weekly sleep")
struct WeeklySleepTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 21)

    private func night(_ daysAgo: Int, hours: Double?) -> DailyMetrics {
        var metrics = DailyMetrics(day: today.adding(days: -daysAgo, calendar: calendar))
        metrics.sleepSeconds = hours.map { $0 * 3_600 }
        return metrics
    }

    private func week(_ hours: [Double?], extra: [DailyMetrics] = []) -> WeeklySleep? {
        WeeklySleep(
            history: hours.enumerated().map { night($0.offset, hours: $0.element) } + extra,
            today: today, calendar: calendar
        )
    }

    @Test func countsShortNightsAndUsualSleep() throws {
        let result = try #require(week([5.5, 7, 7.5, 5, 8, 6, 7]))
        #expect(result.nightsWithData == 7)
        #expect(result.shortNights == 2)
        #expect(result.usualHours == 7)
        #expect(!result.usualIsBelowGuidance)
    }

    @Test func nightsWithoutDataAreNotShortNights() throws {
        let result = try #require(week([nil, 6.5, nil, 6.5, 6.5, nil, nil]))
        #expect(result.nightsWithData == 3)
        #expect(result.shortNights == 0)
        #expect(result.usualHours == 6.5)
        #expect(result.usualIsBelowGuidance)
    }

    @Test func fewNightsReportNoUsualSleep() throws {
        let result = try #require(week([5, 6.5]))
        #expect(result.nightsWithData == 2)
        #expect(result.shortNights == 1)
        #expect(result.usualHours == nil)
        #expect(!result.usualIsBelowGuidance)
    }

    @Test func evenCountUsesTheMiddlePairAndExactlySixIsNotShort() throws {
        let result = try #require(week([6, 7, 8, 6.5]))
        #expect(result.usualHours == 6.75)
        #expect(result.shortNights == 0)
    }

    @Test func invalidNightsAreIgnored() {
        #expect(week([0, -3, 30, .infinity, nil]) == nil)
    }

    @Test func onlyTheLastSevenDaysCount() throws {
        let result = try #require(week([7, 7, 7], extra: [night(7, hours: 4), night(-1, hours: 4)]))
        #expect(result.nightsWithData == 3)
        #expect(result.shortNights == 0)
    }
}
