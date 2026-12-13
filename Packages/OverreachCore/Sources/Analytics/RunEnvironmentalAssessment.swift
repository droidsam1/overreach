import Domain
import Foundation

/// A coarse, versioned weather summary for contextual comparisons. It contains no location or measured values.
public struct RunEnvironmentalAssessment: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public enum HeatLoad: String, Codable, Hashable, Sendable {
        case low, warm, runByEffort, high, veryHigh, unknown
    }

    /// OpenWeather's own scale; this is not the European Air Quality Index.
    public enum AirQuality: String, Codable, Hashable, Sendable {
        case good, fair, moderate, poor, veryPoor
    }

    public enum EstimateSource: String, Codable, Hashable, Sendable {
        case historicalEstimate
    }

    public let version: Int
    public let source: EstimateSource
    public let heatLoad: HeatLoad
    public let airQuality: AirQuality?

    public init(weather: WeatherHour, source: EstimateSource = .historicalEstimate) {
        version = Self.currentVersion
        self.source = source
        heatLoad = Self.heatLoad(weather)
        airQuality = Self.airQuality(weather.airQualityIndex)
    }

    private static func heatLoad(_ weather: WeatherHour) -> HeatLoad {
        guard let temperature = weather.temperatureCelsius, temperature.isFinite,
              (-80...60).contains(temperature) else { return .unknown }
        return switch RunHeatContext.tier(temperatureCelsius: temperature, humidityPercent: weather.humidityPercent) {
        case nil: HeatLoad.low
        case .some(.warm): HeatLoad.warm
        case .some(.runByEffort): HeatLoad.runByEffort
        case .some(.easeOff): HeatLoad.high
        case .some(.postpone): HeatLoad.veryHigh
        }
    }

    private static func airQuality(_ value: Int?) -> AirQuality? {
        switch value {
        case 1: .good
        case 2: .fair
        case 3: .moderate
        case 4: .poor
        case 5: .veryPoor
        default: nil
        }
    }
}
