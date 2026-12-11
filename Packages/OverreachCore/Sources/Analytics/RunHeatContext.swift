import Domain
import Foundation

/// Coaching context only: never changes prescribed pace or training load (ADR-0059).
public enum RunHeatContext {
    public enum Tier: Int, Equatable, Sendable {
        case warm, runByEffort, easeOff, postpone
    }

    public struct Configuration: Sendable {
        public var runByEffortSumFahrenheit: Double = 131
        public var easeOffSumFahrenheit: Double = 151
        public var postponeAboveSumFahrenheit: Double = 180
        public var missingHumidityAboveCelsius: Double = 24

        public init() {}
    }

    public static let evidence = EvidenceReference(key: "heat-run-context", level: .heuristic)

    /// Magnus approximation over liquid water. Missing/invalid humidity cannot support a pace estimate.
    public static func dewPointCelsius(temperature: Double, humidityPercent: Double?) -> Double? {
        guard temperature.isFinite, (-80...60).contains(temperature),
              let humidityPercent, humidityPercent.isFinite, humidityPercent > 0, humidityPercent <= 100
        else { return nil }
        let gamma = log(humidityPercent / 100) + 17.625 * temperature / (243.04 + temperature)
        return 243.04 * gamma / (17.625 - gamma)
    }

    public static func tier(
        temperatureCelsius: Double?, humidityPercent: Double?, configuration: Configuration = Configuration()
    ) -> Tier? {
        guard let temperatureCelsius, temperatureCelsius.isFinite, (-80...60).contains(temperatureCelsius)
        else { return nil }
        guard let dewPoint = dewPointCelsius(temperature: temperatureCelsius, humidityPercent: humidityPercent) else {
            return temperatureCelsius > configuration.missingHumidityAboveCelsius ? .warm : nil
        }
        let sum = (temperatureCelsius + dewPoint) * 9 / 5 + 64
        if sum > configuration.postponeAboveSumFahrenheit { return .postpone }
        if sum >= configuration.easeOffSumFahrenheit { return .easeOff }
        if sum >= configuration.runByEffortSumFahrenheit { return .runByEffort }
        return nil
    }
}
