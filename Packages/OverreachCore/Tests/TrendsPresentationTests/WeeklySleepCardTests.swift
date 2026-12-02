import Analytics
import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Weekly sleep card")
struct WeeklySleepCardTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 21)

    private func card(_ hours: [Double]) throws -> WeeklySleepCard {
        let history = hours.enumerated().map { entry -> DailyMetrics in
            var metrics = DailyMetrics(day: today.adding(days: -entry.offset, calendar: calendar))
            metrics.sleepSeconds = entry.element * 3_600
            return metrics
        }
        return WeeklySleepCard(try #require(WeeklySleep(history: history, today: today, calendar: calendar)))
    }

    @Test func showsCoverageShortNightsAndUsualSleep() throws {
        let card = try card([5.5, 6.5, 6.5, 6, 7])
        #expect(card.rows.map(\.label) == ["Nights with sleep data", "Nights under 6 h", "Usual sleep"])
        #expect(card.rows.map(\.value) == ["5 of 7", "1", "6 h 30 min"])
    }

    @Test func tipAppearsOnlyWhenUsualSleepIsUnderSevenHours() throws {
        let short = try card([6.5, 6.5, 6.5])
        #expect(
            short.tip == "Most adults do best with 7 h of sleep or more. Protect your sleep in heavier training weeks."
        )
        #expect(try card([7, 7.5, 8]).tip == nil)
    }

    @Test func wordingMakesNoIllnessClaim() throws {
        let card = try card([5, 5, 5])
        let text = ([card.tip, card.footnote].compactMap { $0 } + card.rows.map(\.label))
            .joined(separator: " ").lowercased()
        for word in ["illness", "cold", "injury", "prevent", "diagnos"] { #expect(!text.contains(word)) }
    }
}
