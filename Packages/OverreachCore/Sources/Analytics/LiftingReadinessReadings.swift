import Domain
import Foundation

extension LiftingReadinessComparison.Reading {
    /// Supply the time this particular metric became available to the athlete or app.
    /// A daily date alone cannot establish that the measurement preceded a workout.
    public static func metric(
        _ signal: LiftingReadinessComparison.Signal, from day: DailyMetrics, availableAt: Date
    ) -> Self? {
        let value: Double?
        let source: String?
        switch signal {
        case .sleepHours:
            value = day.sleepSeconds.map { $0 / 3600 }
            source = day.sleepOrigin?.rawValue
        case .restingPulse:
            value = day.restingHeartRate
            source = day.restingHeartRateOrigin?.rawValue
        case let .hrv(series):
            guard day.hrvWindow(series.metric) == series.window else { return nil }
            value = day.hrv(series.metric)
            source = series.metric.source.rawValue
        case .energy, .soreness:
            return nil
        }
        guard let value, let source else { return nil }
        return Self(signal: signal, value: value, availableAt: availableAt, source: source)
    }

    public static func checkIn(
        _ signal: LiftingReadinessComparison.Signal, from checkIn: CheckIn, availableAt: Date
    ) -> Self? {
        let value: Int?
        switch signal {
        case .energy: value = checkIn.energy
        case .soreness: value = checkIn.soreness
        default: return nil
        }
        guard let value else { return nil }
        return Self(signal: signal, value: Double(value), availableAt: availableAt, source: "checkIn")
    }
}
