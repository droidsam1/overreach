import Domain
import Foundation

/// Removes what training, sleep, time and, for runs, pace and temperature explain from the session values, before
/// cycle contrasts are taken (`cycle-personal-patterns`, `docs/design/cycle-implementation.md` S11 step 2). Least
/// squares without the window label; the values returned are the residuals. Pure functions.
public enum CycleAdjustment {
    /// Heuristic: days before a session whose session-RPE load is summed.
    public static let loadDays = 7
    /// Heuristic: weeks since the last deload stop counting here.
    public static let maximumWeeksSinceDeload = 8
    /// Heuristic: no result when the window label's variance inflation factor on the terms is above this.
    public static let maximumVarianceInflation = 5.0

    /// The training context behind the terms. It must reach back before the first observation.
    public struct Covariates: Sendable {
        /// Training blocks; only declared ones count.
        public var blocks: [TrainingBlock]
        public var deloads: [ClosedRange<CalendarDay>]
        /// Lifting and running session loads, as `Workload.sessionLoads` gives them.
        public var loads: [SessionLoad]
        /// A day's sleep is the night that ended on it.
        public var metrics: [DailyMetrics]
        /// Degrees Celsius by run identifier.
        public var temperatures: [String: Double]

        public init(
            blocks: [TrainingBlock] = [], deloads: [ClosedRange<CalendarDay>] = [], loads: [SessionLoad] = [],
            metrics: [DailyMetrics] = [], temperatures: [String: Double] = [:]
        ) {
            self.blocks = blocks
            self.deloads = deloads
            self.loads = loads
            self.metrics = metrics
            self.temperatures = temperatures
        }
    }

    /// The observations of the usable complete cycles, off bleeding days, with their values replaced by residuals.
    /// `nil` without a result: nothing on both sides of the window, no more observations than fitted terms, or a
    /// window label that the terms explain too well to separate from them.
    ///
    /// A term unknown for one observation takes the mean of its known values; a term with no known value, or that
    /// repeats other terms, is left out.
    public static func adjusted(
        _ observations: [CycleContrasts.Observation], outcome: CycleContrasts.Outcome, covariates: Covariates,
        history: CycleHistory, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false,
        calendar: Calendar = .current
    ) -> [CycleContrasts.Observation]? {
        let cycles = CycleContrasts.sides(
            of: observations, history: history, mode: mode,
            pregnancyOrBreastfeeding: pregnancyOrBreastfeeding, calendar: calendar
        )
        guard cycles.contains(where: \.hasBoth) else { return nil }
        let fitted = cycles.flatMap { $0.inside + $0.outside }
        let label = cycles.flatMap {
            Array(repeating: 1.0, count: $0.inside.count) + Array(repeating: 0.0, count: $0.outside.count)
        }
        let basis = orthonormalBasis(
            [Array(repeating: 1, count: fitted.count)]
                + terms(of: fitted, outcome: outcome, covariates: covariates, calendar: calendar)
        )
        guard fitted.count > basis.count else { return nil }
        let centred = residuals(of: label, on: Array(basis.prefix(1)))
        let unexplained = residuals(of: label, on: basis)
        // VIF = total / unexplained sum of squares of the label.
        let (total, left) = (dot(centred, centred), dot(unexplained, unexplained))
        guard left > total * 1e-9, total <= left * maximumVarianceInflation else { return nil }
        let values = residuals(of: fitted.map(\.value), on: basis)
        return zip(fitted, values).map { observation, value in
            var result = observation
            result.value = value
            return result
        }
    }

    /// One column per term, unknown values filled with the column's mean.
    private static func terms(
        of observations: [CycleContrasts.Observation], outcome: CycleContrasts.Outcome, covariates: Covariates,
        calendar: Calendar
    ) -> [[Double]] {
        let sleep = Dictionary(
            covariates.metrics.compactMap { metrics in metrics.sleepSeconds.map { (metrics.day, $0 / 60) } },
            uniquingKeysWith: { first, _ in first }
        )
        let first = observations.map(\.day).min()
        var columns: [[Double?]] = [
            observations.map { trainingWeek(on: $0.day, covariates: covariates, calendar: calendar) },
            observations.map { previousLoad(before: $0.day, loads: covariates.loads, calendar: calendar) },
            observations.map { observation in
                first.map { Double(PlanReviewer.days(from: $0, to: observation.day, calendar: calendar)) }
            }
        ]
        // Sleep is no term of its own outcome.
        switch outcome {
        case .liftingRPE, .reps, .runHeartRate, .restingHeartRate, .symptomSeverity, .hrv:
            columns.append(observations.map { sleep[$0.day] })
        case .sleep: break
        }
        switch outcome {
        case .liftingRPE, .reps, .restingHeartRate, .symptomSeverity, .sleep, .hrv: break
        case .runHeartRate:
            columns.append(observations.map(\.pace))
            columns.append(observations.map { covariates.temperatures[$0.id] })
        }
        return columns.compactMap { column in
            let known = column.compactMap { $0.flatMap { $0.isFinite ? $0 : nil } }
            guard !known.isEmpty else { return nil }
            let usual = known.reduce(0, +) / Double(known.count)
            return column.map { value in value.flatMap { $0.isFinite ? $0 : nil } ?? usual }
        }
    }

    /// The week of the declared block covering the day, else the whole weeks since the last deload, capped. `nil`
    /// with neither.
    static func trainingWeek(on day: CalendarDay, covariates: Covariates, calendar: Calendar) -> Double? {
        let latest = covariates.blocks.filter { $0.isDeclared && $0.start <= day }.max { $0.start < $1.start }
        if let block = latest, block.end(calendar: calendar).map({ day < $0 }) ?? true {
            return Double(PlanReviewer.week(of: day, in: block, calendar: calendar))
        }
        guard let end = covariates.deloads.filter({ $0.lowerBound <= day }).map(\.upperBound).max() else {
            return nil
        }
        let weeks = max(0, PlanReviewer.days(from: end, to: day, calendar: calendar)) / 7
        return Double(min(maximumWeeksSinceDeload, weeks))
    }

    /// Summed load of the days before `day`; `nil` when any session among them has an unknown load.
    static func previousLoad(before day: CalendarDay, loads: [SessionLoad], calendar: Calendar) -> Double? {
        let start = day.adding(days: -loadDays, calendar: calendar)
        var total = 0.0
        for session in loads where session.day >= start && session.day < day {
            guard let load = session.load else { return nil }
            total += load
        }
        return total
    }

    /// Modified Gram-Schmidt; a column that the earlier ones already explain is dropped.
    private static func orthonormalBasis(_ columns: [[Double]]) -> [[Double]] {
        var basis: [[Double]] = []
        for column in columns {
            let rest = residuals(of: column, on: basis)
            let norm = dot(rest, rest).squareRoot()
            guard norm > dot(column, column).squareRoot() * 1e-9 else { continue }
            basis.append(rest.map { $0 / norm })
        }
        return basis
    }

    private static func residuals(of values: [Double], on basis: [[Double]]) -> [Double] {
        basis.reduce(values) { rest, unit in
            let weight = dot(rest, unit)
            return zip(rest, unit).map { $0 - weight * $1 }
        }
    }

    private static func dot(_ lhs: [Double], _ rhs: [Double]) -> Double {
        zip(lhs, rhs).reduce(0) { $0 + $1.0 * $1.1 }
    }
}
