import Domain
import Foundation

/// Her own effect of the days before the period on one outcome: shrunk towards no effect, classified, and shown
/// only when two reviews in a row agree (`cycle-personal-patterns`, `docs/design/cycle-implementation.md` S11 steps
/// 3 to 5). It changes no target. Pure functions.
public enum CyclePattern {
    /// Heuristic: the prior variance counts as this many contrasts.
    public static let priorPseudoObservations = 3.0
    /// Heuristic: a difference needs the estimate this many of its standard deviations away from zero.
    public static let differenceDeviations = 2.69
    /// Heuristic: "no meaningful difference" needs this probability of an effect smaller than the minimum.
    public static let negligibleProbability = 0.9
    /// Heuristic: cycles with a contrast at the first reviews.
    public static let firstReviews = [6, 9, 13]
    /// Heuristic: cycles between the later reviews.
    public static let laterReviewInterval = 6

    public enum Result: String, Sendable {
        case difference, noMeaningfulDifference, cannotTell
    }

    public struct Estimate: Hashable, Sendable {
        /// Cycles with a contrast.
        public let cycles: Int
        /// Shrunk effect, in the outcome's unit: window minus the other days.
        public let effect: Double
        /// Standard deviation of the effect.
        public let spread: Double
        public let result: Result
    }

    public struct Review: Hashable, Sendable {
        public let cycles: Int
        /// `nil` when the adjustment gave no result.
        public let estimate: Estimate?
    }

    public struct Pattern: Hashable, Sendable {
        public let outcome: CycleContrasts.Outcome
        /// Cycles with a contrast so far.
        public let cycles: Int
        /// The reviews reached, oldest first.
        public let reviews: [Review]
        /// What to show; `nil` until two reviews in a row agree.
        public let shown: Result?
    }

    /// Heuristic: the smallest effect that matters, in the outcome's unit.
    public static func minimumEffect(of outcome: CycleContrasts.Outcome) -> Double {
        switch outcome {
        case .liftingRPE: 0.5
        case .reps: 1
        case .runHeartRate, .restingHeartRate: 3
        case .symptomSeverity: 1
        case .sleep: 30
        case .hrv: 10
        }
    }

    /// Exploratory outcomes are never labelled a difference.
    public static func isExploratory(_ outcome: CycleContrasts.Outcome) -> Bool {
        switch outcome {
        case .reps, .sleep, .hrv: true
        case .liftingRPE, .runHeartRate, .restingHeartRate, .symptomSeverity: false
        }
    }

    /// Cycle counts of the reviews reached with `cycles` contrasts.
    public static func reviewPoints(upTo cycles: Int) -> [Int] {
        var points = firstReviews
        while let last = points.last, last < cycles { points.append(last + laterReviewInterval) }
        return points.filter { $0 <= cycles }
    }

    /// Step 3 and 4. `noise` is σ0, the standard deviation of one contrast from session scatter alone. `nil`
    /// without contrasts or without any variation to judge them by.
    public static func estimate(contrasts: [Double], noise: Double, minimumEffect: Double) -> Estimate? {
        guard !contrasts.isEmpty, noise.isFinite, minimumEffect > 0 else { return nil }
        let count = Double(contrasts.count)
        let mean = contrasts.reduce(0, +) / count
        let squares = contrasts.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        let variance = (priorPseudoObservations * noise * noise + squares) / (count + 2)
        guard variance > 0, variance.isFinite else { return nil }
        let posterior = 1 / (1 / (minimumEffect * minimumEffect) + count / variance)
        let effect = posterior * count * mean / variance
        let spread = posterior.squareRoot()
        let below = { (limit: Double) in 0.5 * erfc(-(limit - effect) / spread / 2.0.squareRoot()) }
        let result: Result = if abs(effect) > minimumEffect, abs(effect) / spread > differenceDeviations {
            .difference
        } else if below(minimumEffect) - below(-minimumEffect) >= negligibleProbability {
            .noMeaningfulDifference
        } else {
            .cannotTell
        }
        return Estimate(cycles: contrasts.count, effect: effect, spread: spread, result: result)
    }

    /// The result the last two reviews share. An exploratory difference reads as "cannot tell".
    public static func confirmed(_ reviews: [Result?], outcome: CycleContrasts.Outcome) -> Result? {
        guard reviews.count >= 2, let last = reviews[reviews.count - 1], reviews[reviews.count - 2] == last
        else { return nil }
        return last == .difference && isExploratory(outcome) ? .cannotTell : last
    }

    /// Steps 2 to 5 over the session values of `CycleContrasts.observations`. Nothing is stored: each review is
    /// recomputed, adjustment included, from the cycles up to it.
    public static func pattern(
        of observations: [CycleContrasts.Observation], outcome: CycleContrasts.Outcome,
        covariates: CycleAdjustment.Covariates, history: CycleHistory, mode: CycleTrackingMode,
        pregnancyOrBreastfeeding: Bool = false, calendar: Calendar = .current
    ) -> Pattern {
        let complete = CycleContrasts.contrasts(
            of: observations, history: history, mode: mode,
            pregnancyOrBreastfeeding: pregnancyOrBreastfeeding, calendar: calendar
        )
        let reviews = reviewPoints(upTo: complete.count).map { point in
            let end = complete[point - 1].nextStart
            let adjusted = CycleAdjustment.adjusted(
                observations.filter { $0.day < end }, outcome: outcome, covariates: covariates, history: history,
                mode: mode, pregnancyOrBreastfeeding: pregnancyOrBreastfeeding, calendar: calendar
            )
            return Review(cycles: point, estimate: adjusted.flatMap {
                estimate(of: $0, outcome: outcome, history: history, mode: mode, calendar: calendar)
            })
        }
        return Pattern(
            outcome: outcome, cycles: complete.count, reviews: reviews,
            shown: confirmed(reviews.map { $0.estimate?.result }, outcome: outcome)
        )
    }

    /// σ0 = the standard deviation of the adjusted values, ignoring the window, × √(1/a + 1/b), with a and b the
    /// median observations per cycle inside and outside it.
    private static func estimate(
        of adjusted: [CycleContrasts.Observation], outcome: CycleContrasts.Outcome, history: CycleHistory,
        mode: CycleTrackingMode, calendar: Calendar
    ) -> Estimate? {
        // `adjusted` is already empty of anything the gates refuse.
        let cycles = CycleContrasts.sides(
            of: adjusted, history: history, mode: mode, pregnancyOrBreastfeeding: false, calendar: calendar
        ).filter(\.hasBoth)
        let contrasts = CycleContrasts.contrasts(of: adjusted, history: history, mode: mode, calendar: calendar)
        guard adjusted.count > 1,
              let inside = PerformanceComparison.median(cycles.map { Double($0.inside.count) }),
              let outside = PerformanceComparison.median(cycles.map { Double($0.outside.count) })
        else { return nil }
        let mean = adjusted.reduce(0) { $0 + $1.value } / Double(adjusted.count)
        let squares = adjusted.reduce(0) { $0 + ($1.value - mean) * ($1.value - mean) }
        let deviation = (squares / Double(adjusted.count - 1)).squareRoot()
        return estimate(
            contrasts: contrasts.map(\.value), noise: deviation * (1 / inside + 1 / outside).squareRoot(),
            minimumEffect: minimumEffect(of: outcome)
        )
    }
}
