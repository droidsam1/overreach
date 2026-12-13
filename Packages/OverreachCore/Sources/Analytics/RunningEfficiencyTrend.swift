import Domain
import Foundation

/// A descriptive comparison of linked easy runs, independent of pace prescriptions (ADR-0062).
/// The 84-day window, four runs over 28 days, 25% distance tolerance, 10 m/km terrain cap,
/// 5 °C temperature tolerance, and 3% / 5 bpm similarity bands are product heuristics,
/// not validated thresholds for a change in fitness. Evidence: `running-heart-rate-pace`.
public enum RunningEfficiencyTrend {
    public static let evidence = EvidenceReference(key: "running-heart-rate-pace", level: .limited)

    public enum Direction: Equatable, Sendable {
        case improving, steady, declining, mixed
    }

    /// The same terrain limits apply to gross ascent and descent so a rolling loop cannot pass on net grade alone.
    public static func eligibleRuns(
        _ runs: [RunActivity], schedule: [PlannedRun], today: CalendarDay, calendar: Calendar
    ) -> [RunActivity] {
        let start = today.adding(days: -83, calendar: calendar)
        let completions = schedule.filter { $0.purpose == .easy }.compactMap(\.completion)
        return RunDeduplication.removingDuplicates(runs.filter {
            let day = CalendarDay($0.startedAt, calendar: calendar)
            return day >= start && day <= today
        }).filter { run in
            guard run.kind != .race, run.kind != .treadmill, run.isTimeTrial != true,
                  run.distanceMeters.isFinite, let pace = run.paceSecondsPerKm, (120...900).contains(pace),
                  let heartRate = run.averageHeartRate, heartRate.isFinite, heartRate > 0,
                  let climb = run.elevationGainMeters, let descent = run.elevationLossMeters,
                  (0..<(run.distanceMeters / 100)).contains(climb),
                  (0..<(run.distanceMeters / 100)).contains(descent) else { return false }
            return completions.contains { $0.matches(run) }
        }
    }

    /// Compare runs returned by `eligibleRuns`. The newest usable group must span 28 calendar days.
    /// Distance and known temperature must agree pairwise.
    public static func direction(
        for runs: [RunActivity], temperatures: [RunActivity: Double] = [:],
        environmentalAssessments: [RunActivity: RunEnvironmentalAssessment] = [:], calendar: Calendar
    ) -> Direction? {
        let samples = runs.compactMap { run -> Sample? in
            guard let pace = run.paceSecondsPerKm, let heartRate = run.averageHeartRate else { return nil }
            let temperature = temperatures[run].flatMap { $0.isFinite ? $0 : nil }
            return Sample(day: CalendarDay(run.startedAt, calendar: calendar), distance: run.distanceMeters,
                          pace: pace, heartRate: heartRate, temperature: temperature,
                          environment: environmentalAssessments[run])
        }
        let newestFirst = samples.sorted { $0.day > $1.day }
        for index in newestFirst.indices {
            var group: [Sample] = []
            for sample in newestFirst[index...] where group.allSatisfy({ $0.isComparable(to: sample) }) {
                group.append(sample)
            }
            guard group.count >= 4, let newest = group.first, let oldest = group.last,
                  newest.day >= oldest.day.adding(days: 28, calendar: calendar) else { continue }
            let half = group.count / 2
            let early = group.suffix(half)
            let late = group.prefix(half)
            let paceRatio = median(late.map(\.pace)) / median(early.map(\.pace))
            let heartRateChange = median(late.map(\.heartRate)) - median(early.map(\.heartRate))
            // Inclusive similarity bands; compare ratios directly to avoid rounding from subtracting one.
            let faster = paceRatio < 0.97
            let slower = paceRatio > 1.03
            let lower = heartRateChange < -5
            let higher = heartRateChange > 5
            if (faster && !higher) || (lower && !slower) { return .improving }
            if (slower && !lower) || (higher && !faster) { return .declining }
            if !faster && !slower && !lower && !higher { return .steady }
            return .mixed
        }
        return nil
    }

    private struct Sample {
        let day: CalendarDay
        let distance: Double
        let pace: Double
        let heartRate: Double
        let temperature: Double?
        let environment: RunEnvironmentalAssessment?

        func isComparable(to other: Self) -> Bool {
            guard max(distance, other.distance) <= min(distance, other.distance) * 1.25 else { return false }
            if let temperature, let otherTemperature = other.temperature,
               abs(temperature - otherTemperature) > 5 { return false }
            return environmentsComparable(environment, other.environment)
        }
    }

    private static func environmentsComparable(
        _ lhs: RunEnvironmentalAssessment?, _ rhs: RunEnvironmentalAssessment?
    ) -> Bool {
        // Coarse category bands are conservative comparability heuristics, not exposure thresholds.
        guard let lhs, let rhs else { return true }
        guard lhs.heatLoad != .unknown, rhs.heatLoad != .unknown else { return true }
        guard heatDifference(lhs.heatLoad, rhs.heatLoad) <= 1 else { return false }
        guard let leftAir = lhs.airQuality, let rightAir = rhs.airQuality else { return true }
        return abs(airLevel(leftAir) - airLevel(rightAir)) <= 1
    }

    private static func heatDifference(
        _ lhs: RunEnvironmentalAssessment.HeatLoad, _ rhs: RunEnvironmentalAssessment.HeatLoad
    ) -> Int {
        abs(heatLevel(lhs) - heatLevel(rhs))
    }

    private static func heatLevel(_ value: RunEnvironmentalAssessment.HeatLoad) -> Int {
        switch value {
        case .low: 0
        case .warm: 1
        case .runByEffort: 2
        case .high: 3
        case .veryHigh: 4
        case .unknown: 0
        }
    }

    private static func airLevel(_ value: RunEnvironmentalAssessment.AirQuality) -> Int {
        switch value {
        case .good: 1
        case .fair: 2
        case .moderate: 3
        case .poor: 4
        case .veryPoor: 5
        }
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }
}
