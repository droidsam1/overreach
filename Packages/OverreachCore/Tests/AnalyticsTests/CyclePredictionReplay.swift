import Domain
import Foundation

@testable import Analytics

/// The replay of next-period predictions of ADR-0078 ("Update 2026-12-29"): walk-forward forecasts per woman,
/// scored with CRPS, day-0 80 % coverage and day-0 absolute error, and the verdict on whether a model beats another.
enum CyclePredictionReplay {
    /// ADR-0078: besides day 0, forecasts on these cycle days while no period has started.
    static let laterCycleDays = [14, 28, 35]
    /// ADR-0078: the 95 % interval of the CRPS difference (bootstrap by woman) is below zero.
    static let confidence = 0.95
    /// ADR-0078: day-0 80 % coverage is between 77 % and 86 %.
    static let coverageBand = 0.77...0.86
    /// ADR-0078: day-0 MAE is no more than this many days worse than the median of the last 6 cycles.
    static let maximumExcessError = 0.1
    /// The test's own choice; the ADR names no number of resamples.
    static let resamples = 2_000
    static let bootstrapSeed: UInt64 = 1_137

    /// Probabilities of consecutive whole lengths, the first of them `first`.
    struct Distribution {
        let first: Int
        let masses: [Double]

        var last: Int { first + masses.count - 1 }

        /// The smallest length whose cumulative probability reaches `share`, as `CycleLengthDistribution` does.
        func quantile(_ share: Double) -> Int {
            var total = 0.0
            for (offset, mass) in masses.enumerated() {
                total += mass
                if total >= share { return first + offset }
            }
            return last
        }

        /// The 10th to 90th percentile.
        var shownDays: ClosedRange<Int> {
            quantile(CycleLengthDistribution.lowerQuantile)...quantile(CycleLengthDistribution.upperQuantile)
        }

        /// Sum over whole days d of (F(d) - [d >= actual])². Outside the days summed, both terms are equal.
        func crps(actual: Int) -> Double {
            var cumulative = 0.0
            var score = 0.0
            for day in min(first, actual)..<max(last, actual) {
                if day >= first, day <= last { cumulative += masses[day - first] }
                if day > last { cumulative = 1 }
                let error = cumulative - (day >= actual ? 1 : 0)
                score += error * error
            }
            return score
        }
    }

    /// A model to replay: from all earlier lengths, oldest first and flagged as the app would have had them then, the
    /// age and the cycle day (0: the cycle has just started, nothing is conditioned on), a distribution of this cycle's
    /// length. Long and probably missed lengths are included, so a model may weigh them itself.
    struct Model: Sendable {
        let name: String
        let forecast: @Sendable (_ earlier: [CycleHistory.Length], _ age: CycleAge?, _ cycleDay: Int) -> Distribution?
    }

    /// The S5 baseline read as a distribution, unwidened.
    static let unconditioned = Model(name: "baseline") { earlier, age, _ in
        baseline(earlier, age: age).map(Distribution.init)
    }

    /// The same with the elapsed-day update.
    static let elapsedDay = Model(name: "elapsed-day") { earlier, age, cycleDay in
        guard let start = baseline(earlier, age: age) else { return nil }
        guard cycleDay > 0 else { return Distribution(start) }
        return start.conditioned(onCycleDay: cycleDay).map(Distribution.init)
    }

    private static func baseline(_ earlier: [CycleHistory.Length], age: CycleAge?) -> CycleLengthDistribution? {
        CycleLengthDistribution(lengths: CycleHistory.usableDays(earlier), age: age, widened: false)
    }

    /// Complete cycles of one woman, oldest first.
    struct Woman {
        let lengths: [CycleHistory.Length]
        let birthYear: Int?

        init(days: [Int], birthYear: Int? = nil) {
            var start = CycleFixture.today
            lengths = days.map { count in
                let end = start.adding(days: count, calendar: CycleFixture.calendar)
                defer { start = end }
                return CycleHistory.Length(start: start, end: end, days: count, answer: nil)
            }
            self.birthYear = birthYear
        }
    }

    struct ScoredCycle: Equatable {
        let actual: Int
        /// Every length before this cycle, flagged as the app would have had them then.
        let earlier: [CycleHistory.Length]
        let age: CycleAge?

        /// Day 0, then the later days on which no period had started yet.
        var forecastDays: [Int] { [0] + laterCycleDays.filter { actual >= $0 } }
    }

    /// The cycles `NextPeriodPrediction.score` scores, with the same flags applied to each prefix. A long cycle that
    /// S5 flags as a probably missed log, with no answer, is neither scored nor used by the baselines, and that
    /// includes a long cycle that really happened.
    static func scoredCycles(_ woman: Woman) -> [ScoredCycle] {
        let lengths = woman.lengths
        return lengths.indices.dropFirst().compactMap { index in
            let actual = CycleHistory.flagged(Array(lengths[...index]))[index]
            let age = CycleAge(birthYear: woman.birthYear, year: actual.start.year)
            let earlier = CycleHistory.flagged(Array(lengths[..<index]))
            guard actual.isUsable, age?.reachesUpperLimit != true, !CycleHistory.usableDays(earlier).isEmpty
            else { return nil }
            return ScoredCycle(actual: actual.days, earlier: earlier, age: age)
        }
    }

    /// How one model did.
    struct Result {
        /// Mean CRPS over all forecasts of each woman with a scored cycle.
        let crpsByWoman: [Double]
        let scored: Int
        /// Share of all scored cycles, pooled over women, inside the day-0 10th to 90th percentile.
        let coverage: Double
        /// Day-0 absolute error of the predictive median, mean over all scored cycles pooled over women.
        let error: Double
        /// The same for the median of the earlier usable lengths among the last 6.
        let medianError: Double

        var crps: Double { crpsByWoman.reduce(0, +) / Double(crpsByWoman.count) }
    }

    /// CRPS is averaged per woman over her forecasts; coverage and both absolute errors are pooled over all scored
    /// cycles, so a woman with more cycles weighs more in those. `nil` when nothing is scored, or when a model gives no
    /// distribution for a forecast: models are compared on the same forecasts or not at all.
    static func replay(_ model: Model, women: [[ScoredCycle]]) -> Result? {
        var crpsByWoman: [Double] = []
        var scored = 0
        var covered = 0
        var error = 0.0
        var medianError = 0.0
        for cycles in women where !cycles.isEmpty {
            var total = 0.0
            var forecasts = 0
            for cycle in cycles {
                for day in cycle.forecastDays {
                    guard let distribution = model.forecast(cycle.earlier, cycle.age, day) else { return nil }
                    total += distribution.crps(actual: cycle.actual)
                    forecasts += 1
                    guard day == 0 else { continue }
                    covered += distribution.shownDays.contains(cycle.actual) ? 1 : 0
                    error += Double(abs(distribution.quantile(0.5) - cycle.actual))
                    let median = CycleHistory.median(CycleHistory.usableDays(cycle.earlier))
                    medianError += abs(median - Double(cycle.actual))
                }
            }
            scored += cycles.count
            crpsByWoman.append(total / Double(forecasts))
        }
        guard scored > 0 else { return nil }
        let count = Double(scored)
        return Result(
            crpsByWoman: crpsByWoman, scored: scored, coverage: Double(covered) / count,
            error: error / count, medianError: medianError / count
        )
    }

    /// Percentile interval of the mean, resampling the values (one per woman) with replacement.
    static func bootstrapInterval(
        _ values: [Double], resamples: Int = resamples, seed: UInt64 = bootstrapSeed
    ) -> ClosedRange<Double> {
        var random = SeededGenerator(state: seed)
        let means = (0..<resamples).map { _ in
            var total = 0.0
            for _ in values.indices { total += values[Int.random(in: values.indices, using: &random)] }
            return total / Double(values.count)
        }.sorted()
        let tail = (1 - confidence) / 2
        let index = { (share: Double) in Int((share * Double(resamples - 1)).rounded()) }
        return means[index(tail)]...means[index(1 - tail)]
    }

    struct Verdict: Equatable {
        let isCRPSBetter: Bool
        let isCalibrated: Bool
        let isErrorAcceptable: Bool

        var beats: Bool { isCRPSBetter && isCalibrated && isErrorAcceptable }

        var text: String {
            if beats { return "beats" }
            let failed = [
                isCRPSBetter ? nil : "CRPS", isCalibrated ? nil : "coverage", isErrorAcceptable ? nil : "MAE",
            ].compactMap { $0 }
            return "does not beat (\(failed.joined(separator: ", ")))"
        }
    }

    /// `difference` is the interval of candidate minus reference CRPS; the rest is the candidate's.
    static func verdict(
        difference: ClosedRange<Double>, coverage: Double, error: Double, medianError: Double
    ) -> Verdict {
        Verdict(
            isCRPSBetter: difference.upperBound < 0,
            isCalibrated: coverageBand.contains(coverage),
            isErrorAcceptable: error <= medianError + maximumExcessError
        )
    }

    struct Comparison {
        let candidate: String
        let reference: String
        let meanDifference: Double
        let interval: ClosedRange<Double>
        let verdict: Verdict
    }

    struct Report {
        let cohort: String
        let women: Int
        let results: [(name: String, result: Result)]
        let comparisons: [Comparison]

        var table: String {
            let number = { (value: Double) in String(format: "%.3f", value) }
            var lines = ["\(cohort): \(women) women, \(results.first?.result.scored ?? 0) scored cycles"]
            for (name, result) in results {
                lines.append(
                    "  \(name): CRPS \(number(result.crps)), day-0 coverage \(number(result.coverage)), "
                        + "day-0 MAE \(number(result.error)) (median of 6: \(number(result.medianError)))"
                )
            }
            for comparison in comparisons {
                lines.append(
                    "  \(comparison.candidate) - \(comparison.reference): \(number(comparison.meanDifference)) "
                        + "[\(number(comparison.interval.lowerBound)), \(number(comparison.interval.upperBound))] "
                        + "-> \(comparison.verdict.text)"
                )
            }
            return lines.joined(separator: "\n")
        }
    }

    /// Replays every model on the same cycles. In the order given, each is compared with the one that would ship so
    /// far (ADR-0078): the first, then whichever beat it.
    static func report(cohort: String, women: [Woman], models: [Model] = [unconditioned, elapsedDay]) -> Report? {
        let cycles = women.map(scoredCycles).filter { !$0.isEmpty }
        let results = models.compactMap { model in
            replay(model, women: cycles).map { (name: model.name, result: $0) }
        }
        guard results.count == models.count, var shipped = results.first else { return nil }
        var comparisons: [Comparison] = []
        for candidate in results.dropFirst() {
            let differences = zip(candidate.result.crpsByWoman, shipped.result.crpsByWoman).map { $0 - $1 }
            let interval = bootstrapInterval(differences)
            let verdict = verdict(
                difference: interval, coverage: candidate.result.coverage, error: candidate.result.error,
                medianError: candidate.result.medianError
            )
            comparisons.append(
                Comparison(
                    candidate: candidate.name, reference: shipped.name,
                    meanDifference: differences.reduce(0, +) / Double(differences.count), interval: interval,
                    verdict: verdict
                )
            )
            if verdict.beats { shipped = candidate }
        }
        return Report(cohort: cohort, women: cycles.count, results: results, comparisons: comparisons)
    }
}

extension CyclePredictionReplay.Distribution {
    init(_ distribution: CycleLengthDistribution) {
        first = CycleLengthDistribution.lengths.lowerBound
        masses = CycleLengthDistribution.lengths.map { distribution.probability(of: $0) }
    }
}
