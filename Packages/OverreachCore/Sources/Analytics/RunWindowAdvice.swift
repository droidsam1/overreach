import Domain
import Foundation

/// Ranks forecast start times over the full planned duration. This is informational weather context, not a safety
/// guarantee: missing conditions remain visible as unknown and are never scored as favorable.
public enum RunWindowAdvice {
    public static let evidence = RunHeatContext.evidence
    public enum Recommendation: Equatable, Sendable {
        case useWindow
        case easeEffort
        case deferOptionalRun
        case weatherUnknown
    }

    public struct Window: Equatable, Sendable, Identifiable {
        public let start: Date
        public let end: Date
        public let recommendation: Recommendation
        public let reasons: [Reason]
        public let airQualityIndex: Int?
        public let coverage: Double
        public var id: Date { start }
    }

    public enum Reason: Equatable, Sendable {
        case cooler
        case heat(RunHeatContext.Tier)
        case dry
        case rainLikely
        case airQuality(Int)
        case airQualityUnknown
        case forecastIncomplete
        case staleForecast
    }

    private struct Score: Comparable {
        let deferPenalty: Int
        let heatPenalty: Int
        let airQualityPenalty: Int
        let rainPenalty: Int
        let unknownPenalty: Int
        let start: Date

        static func < (lhs: Self, rhs: Self) -> Bool {
            (lhs.deferPenalty, lhs.heatPenalty, lhs.airQualityPenalty, lhs.rainPenalty, lhs.unknownPenalty, lhs.start)
                < (rhs.deferPenalty, rhs.heatPenalty, rhs.airQualityPenalty, rhs.rainPenalty, rhs.unknownPenalty,
                   rhs.start)
        }
    }

    private struct Conditions {
        let heat: RunHeatContext.Tier?
        let aqi: Int?
        let hasUnknownAQI: Bool
        let rainLikely: Bool
        let allDry: Bool
        let incompleteWeather: Bool
    }

    /// Evaluate hourly starts within the athlete's available interval. Only starts covered by every forecast step
    /// across the complete run are included. The caller can display incomplete coverage separately.
    public static func rank(
        forecast: [WeatherHour], availability: DateInterval, duration: TimeInterval, isStale: Bool = false,
        step: TimeInterval = 3_600
    ) -> [Window] {
        guard duration.isFinite, duration > 0, step.isFinite, step > 0,
              availability.duration >= duration else { return [] }
        let hours = forecast.filter { $0.date.timeIntervalSince1970.isFinite }
            .sorted { $0.date < $1.date }
        guard !hours.isEmpty else { return [] }
        var candidates: [Window] = []
        var start = availability.start
        while start.addingTimeInterval(duration) <= availability.end {
            let end = start.addingTimeInterval(duration)
            let pieces = coveredPieces(start: start, end: end, forecast: hours)
            if !pieces.isEmpty {
                candidates.append(makeWindow(
                    start: start, end: end, pieces: pieces, duration: duration, isStale: isStale
                ))
            }
            start = start.addingTimeInterval(step)
        }
        return candidates.sorted { score($0) < score($1) }
    }

    private static func coveredPieces(start: Date, end: Date, forecast: [WeatherHour]) -> [WeatherHour] {
        var cursor = start
        var pieces: [WeatherHour] = []
        for hour in forecast where hour.date < end && hour.date.addingTimeInterval(hour.duration) > cursor {
            guard hour.date <= cursor else { return [] }
            pieces.append(hour)
            cursor = min(end, hour.date.addingTimeInterval(hour.duration))
            if cursor >= end { return pieces }
        }
        return []
    }

    private static func makeWindow(
        start: Date, end: Date, pieces: [WeatherHour], duration: TimeInterval, isStale: Bool
    ) -> Window {
        let conditions = assess(pieces)
        let coverage = min(1, pieces.reduce(0) { $0 + $1.duration } / duration)
        let reasons = reasons(conditions, coverage: coverage, isStale: isStale)
        let recommendation = recommendation(conditions, coverage: coverage, isStale: isStale)
        return Window(
            start: start, end: end, recommendation: recommendation, reasons: reasons,
            airQualityIndex: conditions.aqi, coverage: coverage
        )
    }

    private static func assess(_ pieces: [WeatherHour]) -> Conditions {
        let heatTiers = pieces.compactMap {
            RunHeatContext.tier(temperatureCelsius: $0.temperatureCelsius, humidityPercent: $0.humidityPercent)
        }
        let worstHeat = heatTiers.max { heatPenalty($0) < heatPenalty($1) }
        let aqis = pieces.compactMap { validAQI($0.airQualityIndex) }
        let worstAQI = aqis.max()
        let missingAQI = pieces.contains { validAQI($0.airQualityIndex) == nil }
        let rainLikely = pieces.contains { validPrecipitation($0.precipitationProbability).map { $0 >= 0.5 } == true }
        let allDry = pieces.allSatisfy { validPrecipitation($0.precipitationProbability).map { $0 < 0.25 } == true }
        let incompleteWeather = pieces.contains { hour in
            guard let temperature = hour.temperatureCelsius, temperature.isFinite, (-80...60).contains(temperature),
                  validPrecipitation(hour.precipitationProbability) != nil else { return true }
            return false
        }
        return Conditions(
            heat: worstHeat, aqi: worstAQI, hasUnknownAQI: missingAQI,
            rainLikely: rainLikely, allDry: allDry, incompleteWeather: incompleteWeather
        )
    }

    private static func reasons(_ conditions: Conditions, coverage: Double, isStale: Bool) -> [Reason] {
        var reasons: [Reason] = []
        if let heat = conditions.heat { reasons.append(.heat(heat)) } else { reasons.append(.cooler) }
        if conditions.allDry { reasons.append(.dry) }
        if conditions.rainLikely { reasons.append(.rainLikely) }
        if let aqi = conditions.aqi { reasons.append(.airQuality(aqi)) }
        if conditions.hasUnknownAQI { reasons.append(.airQualityUnknown) }
        if coverage < 1 || conditions.incompleteWeather { reasons.append(.forecastIncomplete) }
        if isStale { reasons.append(.staleForecast) }
        return reasons
    }

    private static func recommendation(
        _ conditions: Conditions, coverage: Double, isStale: Bool
    ) -> Recommendation {
        // OpenWeather categories are provider specific. Poor and very poor air quality take precedence over heat.
        if conditions.heat == .postpone || conditions.aqi == 5 { return .deferOptionalRun }
        if conditions.heat == .easeOff || conditions.heat == .runByEffort || conditions.aqi == 4 {
            return .easeEffort
        }
        if coverage < 1 || conditions.incompleteWeather || conditions.hasUnknownAQI || isStale {
            return .weatherUnknown
        }
        return .useWindow
    }

    private static func score(_ window: Window) -> Score {
        let heat = window.reasons.compactMap { reason -> RunHeatContext.Tier? in
            if case let .heat(tier) = reason { return tier }
            return nil
        }.max { heatPenalty($0) < heatPenalty($1) }
        let aqi = window.airQualityIndex
        let rain = window.reasons.contains(.rainLikely)
        return Score(
            deferPenalty: window.recommendation == .deferOptionalRun ? 1 : 0,
            heatPenalty: heat.map(heatPenalty) ?? 0,
            airQualityPenalty: aqi.map { max(0, $0 - 1) } ?? 5,
            rainPenalty: rain ? 1 : 0,
            unknownPenalty: window.recommendation == .weatherUnknown ? 1 : 0,
            start: window.start
        )
    }

    private static func heatPenalty(_ tier: RunHeatContext.Tier) -> Int { tier.rawValue }

    private static func validAQI(_ value: Int?) -> Int? {
        guard let value, (1...5).contains(value) else { return nil }
        return value
    }

    private static func validPrecipitation(_ value: Double?) -> Double? {
        guard let value, value.isFinite, (0...1).contains(value) else { return nil }
        return value
    }
}
