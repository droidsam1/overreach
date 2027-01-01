import Foundation

@testable import Analytics

/// Synthetic cohorts for the replay of ADR-0078. The ADR asks for them to check that the code is correct and
/// calibrated; their sizes and effects are the test's own and describe no real population.
///
/// A long cycle that S5 flags as a probably missed log is neither scored nor used by the baselines while unanswered,
/// and none is answered here. That includes the really long cycles injected by `longShare`, so a cohort's numbers say
/// nothing about forecasting those.
struct CyclePredictionCohort {
    /// Complete cycles per woman.
    static let cycleCounts = 4...24

    let name: String
    let seed: UInt64
    /// Ages at the first cycle.
    var ages = 26...38
    /// Each woman's usual length.
    var means = 27.0...31.0
    /// Spread of her own cycles around it, by age.
    var deviation: @Sendable (_ age: Int) -> Double
    /// Share of cycles that are really long, and by how many days.
    var longShare = 0.0
    var longExtra = 10...25
    /// Share of periods not logged, which joins the cycle with the next one.
    var missedShare = 0.0
    var womenCount = 200

    /// Spread equal to the model's prior for these ages: the data are as the baseline assumes them. Its
    /// day-0 coverage sits on the upper bound of ADR-0078's band: across seeds at 200 women it ranged 0.850-0.869.
    /// This cohort is larger to narrow that spread.
    static let matched = CyclePredictionCohort(
        name: "matched", seed: 1, deviation: { _ in NextPeriodPrediction.narrowPriorDeviation }, womenCount: 2_000
    )
    static let regular = CyclePredictionCohort(name: "regular", seed: 2) { _ in 1.5 }
    static let irregular = CyclePredictionCohort(name: "irregular", seed: 3, means: 27...36) { _ in 6 }
    static let longCycles = CyclePredictionCohort(
        name: "long cycles", seed: 4, deviation: { _ in 2 }, longShare: 0.1
    )
    static let missedLogs = CyclePredictionCohort(
        name: "missed logs", seed: 5, deviation: { _ in 2 }, missedShare: 0.08
    )
    static let mixedAges = CyclePredictionCohort(name: "mixed ages", seed: 6, ages: 16...52) { age in
        switch age {
        case ..<26: 3.5
        case 26...41: 2.5
        default: 6
        }
    }

    static let all = [matched, regular, irregular, longCycles, missedLogs, mixedAges]

    func women() -> [CyclePredictionReplay.Woman] {
        var random = SeededGenerator(state: seed)
        return (0..<womenCount).map { _ in
            let age = Int.random(in: ages, using: &random)
            let mean = Double.random(in: means, using: &random)
            let count = Int.random(in: Self.cycleCounts, using: &random)
            var logged: [Int] = []
            var unlogged = 0
            while logged.count < count {
                var days = Int((mean + deviation(age) * Self.normal(&random)).rounded())
                if Double.random(in: 0..<1, using: &random) < longShare {
                    days += Int.random(in: longExtra, using: &random)
                }
                days = min(85, max(15, days)) + unlogged
                if unlogged == 0, Double.random(in: 0..<1, using: &random) < missedShare {
                    unlogged = days
                } else {
                    logged.append(days)
                    unlogged = 0
                }
            }
            return CyclePredictionReplay.Woman(days: logged, birthYear: CycleFixture.birthYear(age: age))
        }
    }

    /// Box-Muller.
    private static func normal(_ random: inout SeededGenerator) -> Double {
        let radius = (-2 * log(Double.random(in: Double.leastNonzeroMagnitude..<1, using: &random))).squareRoot()
        return radius * cos(2 * .pi * Double.random(in: 0..<1, using: &random))
    }
}

/// A local cycle-length corpus in the replay's own format, not that of any published dataset: one woman per line,
/// her cycle lengths in days oldest first, separated by commas. `#` starts a comment. A line may start with her age
/// at the first of these cycles and a colon (`31: 28,29,30`); without it the age is unknown.
enum CyclePredictionCorpus {
    struct InvalidLine: Error, Equatable {
        /// Counted from 1.
        let number: Int
    }

    static func women(_ text: String) throws -> [CyclePredictionReplay.Woman] {
        try text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
            .compactMap { index, line in
                let content = line.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
                guard !content.isEmpty else { return nil }
                let number = { (field: Substring) in
                    guard let value = Int(field.trimmingCharacters(in: .whitespaces)), value > 0 else {
                        throw InvalidLine(number: index + 1)
                    }
                    return value
                }
                let parts = content[...].split(separator: ":", omittingEmptySubsequences: false)
                guard parts.count <= 2, let lengths = parts.last else { throw InvalidLine(number: index + 1) }
                let age = parts.count == 2 ? try number(parts[0]) : nil
                return try CyclePredictionReplay.Woman(
                    days: lengths.split(separator: ",", omittingEmptySubsequences: false).map(number),
                    birthYear: age.map { CycleFixture.birthYear(age: $0) }
                )
            }
    }
}
