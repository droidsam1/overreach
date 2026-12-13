import Analytics
import Domain
import Foundation
import Testing

struct RunEnvironmentalAssessmentTests {
    @Test func storesOnlyVersionedCoarseWeatherCategories() throws {
        let assessment = RunEnvironmentalAssessment(
            weather: WeatherHour(date: Date(), temperatureCelsius: 31, humidityPercent: 70, airQualityIndex: 4)
        )
        #expect(assessment.version == RunEnvironmentalAssessment.currentVersion)
        #expect(assessment.source == .historicalEstimate)
        #expect(assessment.heatLoad == .high)
        #expect(assessment.airQuality == .poor)
        let data = try JSONEncoder().encode(assessment)
        let decoded = try JSONDecoder().decode(RunEnvironmentalAssessment.self, from: data)
        #expect(decoded == assessment)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(!json.contains("31"))
    }

    @Test func unknownAndOutOfRangeValuesRemainUnknown() {
        let assessment = RunEnvironmentalAssessment(
            weather: WeatherHour(date: Date(), temperatureCelsius: .nan, airQualityIndex: 9)
        )
        #expect(assessment.heatLoad == .unknown)
        #expect(assessment.airQuality == nil)
    }
}
