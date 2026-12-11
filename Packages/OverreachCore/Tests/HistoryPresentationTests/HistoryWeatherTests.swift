import Domain
import Foundation
@testable import HistoryPresentation
import PresentationKit
import Testing

@Suite("Recorded run heat context")
struct HistoryWeatherTests {
    @Test func recordedWeatherIncludesTheSharedNoteAndDisclaimer() throws {
        let hot = WeatherHour(date: .distantPast, temperatureCelsius: 30, humidityPercent: 80)
        let metrics = HistoryMetric.weather(hot, format: Format())
        let note = try #require(RunHeatText.note(for: hot))
        #expect(metrics.contains { $0.value == note })
        #expect(note.contains(HealthAdviceText.disclaimer))
        let cool = WeatherHour(date: .distantPast, temperatureCelsius: 15, humidityPercent: 50)
        #expect(RunHeatText.note(for: cool) == nil)
        #expect(HistoryMetric.weather(WeatherHour(date: .distantPast), format: Format()).isEmpty)
    }
}
