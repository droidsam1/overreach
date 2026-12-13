import Analytics
import Domain
import Foundation
import Testing

struct RunWindowAdviceTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func ranksWholeSessionWindowsByWorstHeatAndAirQuality() throws {
        let hours = [
            hour(0, temperature: 36, humidity: 75, aqi: 1),
            hour(1, temperature: 29, humidity: 70, aqi: 4),
            hour(2, temperature: 18, humidity: 50, aqi: 1),
            hour(3, temperature: 19, humidity: 50, aqi: 1),
        ]
        let availability = DateInterval(start: start, end: start.addingTimeInterval(4 * 3_600))
        let ranked = RunWindowAdvice.rank(forecast: hours, availability: availability, duration: 3_600)

        #expect(ranked.map(\.start) == [start.addingTimeInterval(2 * 3_600), start.addingTimeInterval(3 * 3_600),
                                         start.addingTimeInterval(3_600), start])
        #expect(ranked[0].recommendation == .useWindow)
        #expect(ranked[2].recommendation == .easeEffort)
        #expect(ranked[3].recommendation == .deferOptionalRun)
        #expect(ranked[0].end == start.addingTimeInterval(3 * 3_600))
    }

    @Test func requiresContinuousCoverageForTheFullRun() {
        let forecast = [hour(0, temperature: 18, humidity: 50, aqi: 1),
                        hour(2, temperature: 18, humidity: 50, aqi: 1)]
        let availability = DateInterval(start: start, end: start.addingTimeInterval(3 * 3_600))
        let ranked = RunWindowAdvice.rank(forecast: forecast, availability: availability, duration: 2 * 3_600)
        #expect(ranked.isEmpty)
    }

    @Test func missingOrInvalidAQIIsUnknownAndNotRankedAsGood() {
        let forecast = [
            hour(0, temperature: 18, humidity: 50, aqi: nil),
            hour(1, temperature: 18, humidity: 50, aqi: 1),
        ]
        let availability = DateInterval(start: start, end: start.addingTimeInterval(2 * 3_600))
        let ranked = RunWindowAdvice.rank(forecast: forecast, availability: availability, duration: 3_600)
        #expect(ranked.first?.start == start.addingTimeInterval(3_600))
        #expect(ranked[1].recommendation == .weatherUnknown)
        #expect(ranked[1].reasons.contains(.airQualityUnknown))
    }

    @Test func missingWeatherVariablesDoNotCreateAFavorableWindow() {
        let weather = WeatherHour(date: start, precipitationProbability: 0)
        let availability = DateInterval(start: start, end: start.addingTimeInterval(3_600))
        let ranked = RunWindowAdvice.rank(forecast: [weather], availability: availability, duration: 3_600)
        #expect(ranked.first?.recommendation == .weatherUnknown)
        #expect(ranked.first?.reasons.contains(.forecastIncomplete) == true)
    }

    @Test func poorAndVeryPoorOpenWeatherCategoriesChangeTheAdvice() {
        let forecast = [
            hour(0, temperature: 18, humidity: 50, aqi: 4),
            hour(1, temperature: 18, humidity: 50, aqi: 5),
        ]
        let availability = DateInterval(start: start, end: start.addingTimeInterval(2 * 3_600))
        let ranked = RunWindowAdvice.rank(forecast: forecast, availability: availability, duration: 3_600)

        #expect(ranked.first?.start == start)
        #expect(ranked.first?.recommendation == .easeEffort)
        #expect(ranked.last?.recommendation == .deferOptionalRun)
    }

    private func hour(_ offset: Int, temperature: Double, humidity: Double, aqi: Int?) -> WeatherHour {
        WeatherHour(
            date: start.addingTimeInterval(Double(offset) * 3_600), temperatureCelsius: temperature,
            humidityPercent: humidity, precipitationProbability: 0, airQualityIndex: aqi
        )
    }
}
