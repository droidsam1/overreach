import Analytics
import Domain
import Foundation
import Testing

/// The ship gate of `cycle-personal-patterns` (`docs/design/cycle-implementation.md` S11): on histories where the
/// cycle changes nothing, at most 5 % may ever show a difference on a primary outcome.
@Suite("Replay of the cycle pattern method")
struct CyclePatternReplayTests {
    /// Every combination of the generator's switches once. `CYCLE_REPLAY_HISTORIES` runs a longer replay.
    private static let histories = ProcessInfo.processInfo.environment["CYCLE_REPLAY_HISTORIES"]
        .flatMap(Int.init) ?? SyntheticHistory.combinations

    @Test("no-effect histories show a difference in at most 5 % of cases")
    func falseDifferenceRate() async {
        let count = Self.histories
        let shown = await withTaskGroup(of: Set<CycleContrasts.Outcome>.self) { group in
            for index in 0..<count {
                group.addTask { SyntheticHistory(index: index).outcomesShowingADifference() }
            }
            return await group.reduce(into: [Set<CycleContrasts.Outcome>]()) { $0.append($1) }
        }
        let any = shown.filter { !$0.isEmpty }.count
        let rate = Double(any) / Double(count)
        let byOutcome = SyntheticHistory.primaryOutcomes.map { outcome in
            "\(outcome.rawValue) \(shown.filter { $0.contains(outcome) }.count)"
        }
        print("Cycle pattern replay: \(any) of \(count) no-effect histories show a difference "
            + "(\(rate * 100) %); by outcome: \(byOutcome.joined(separator: ", "))")
        #expect(rate <= 0.05)
    }

    @Test("the same generator with a real effect does show it")
    func power() {
        // Guards the replay against passing because nothing could ever be found.
        let found = (0..<6).map {
            SyntheticHistory(index: $0, effectInMinimumEffects: 4).outcomesShowingADifference()
        }
        for outcome in SyntheticHistory.primaryOutcomes {
            #expect(found.contains { $0.contains(outcome) }, "\(outcome)")
        }
    }
}

/// 39 complete cycles of sessions and days whose values do not depend on the cycle: AR(1) noise, gaps in the log and
/// in training, declared training blocks aligned with the cycle or not, drift, and shuffled or shifted labels. The
/// specification names these features, not their sizes; the sizes here are the test's own.
struct SyntheticHistory {
    enum Blocks: CaseIterable {
        case none, alignedWithCycle, independent
    }

    enum Labels: CaseIterable {
        /// Values are drawn without reference to the cycle.
        case independent
        /// Values carry a window effect and are then shuffled over their days.
        case shuffled
        /// Values carry a window effect of another cycle history, so the logged one is shifted against it.
        case shifted
    }

    /// Where the effect's windows are, and the days without training.
    struct Gaps {
        let effectStarts: [Int]
        let breaks: Set<Int>
    }

    static let cycles = 39
    static let correlations = [0.0, 0.4, 0.8]
    static let combinations = correlations.count * Blocks.allCases.count * Labels.allCases.count * 4
    static let primaryOutcomes = CycleContrasts.Outcome.allCases.filter { !CyclePattern.isExploratory($0) }

    private let correlation: Double
    private let blocks: Blocks
    private let labels: Labels
    private let drifts: Bool
    private let hasGaps: Bool
    /// Noise relative to the base scale of each outcome.
    private let noise: Double
    private let effect: Double
    private let seed: UInt64

    init(index: Int, effectInMinimumEffects effect: Double = 0) {
        var rest = index
        func take(_ count: Int) -> Int {
            defer { rest /= count }
            return rest % count
        }
        correlation = Self.correlations[take(Self.correlations.count)]
        blocks = Blocks.allCases[take(Blocks.allCases.count)]
        // The power check needs values that stay tied to the logged cycle.
        labels = effect == 0 ? Labels.allCases[take(Labels.allCases.count)] : .independent
        drifts = take(2) == 1
        hasGaps = take(2) == 1
        seed = UInt64(index) &* 0x2545_F491_4F6C_DD1D &+ 1
        var random = SeededGenerator(state: seed ^ 0xA5A5)
        noise = [0.5, 1, 2][Int.random(in: 0..<3, using: &random)]
        self.effect = effect
    }

    /// The primary outcomes for which two reviews in a row found a difference, at any time.
    func outcomesShowingADifference() -> Set<CycleContrasts.Outcome> {
        let calendar = CycleFixture.calendar
        var random = SeededGenerator(state: seed)
        let starts = Self.starts(&random)
        let shiftedStarts = Self.starts(&random)
        let end = starts[starts.count - 1] + 1
        let days = (0...end).map { CycleFixture.day($0 - end) }
        // A missed log: the period happened but was never logged, which joins two cycles.
        let logged = starts.enumerated().filter { index, _ in
            !hasGaps || index == 0 || index == starts.count - 1 || Double.random(in: 0..<1, using: &random) > 0.08
        }.map(\.element)
        let history = CycleHistory(
            events: logged.flatMap { start in
                (start..<min(start + 5, end + 1)).map { MenstrualEvent(day: days[$0], flow: .medium) }
            },
            on: days[end], calendar: calendar
        )
        let breaks = hasGaps ? Self.breaks(days: end, &random) : []
        let covariates = covariates(starts: starts, days: days, &random)
        var result: Set<CycleContrasts.Outcome> = []
        for outcome in Self.primaryOutcomes {
            let observations = observations(
                outcome, days: days,
                gaps: Gaps(effectStarts: labels == .shifted ? shiftedStarts : starts, breaks: breaks),
                covariates: covariates, &random
            )
            let reviews = CyclePattern.pattern(
                of: observations, outcome: outcome, covariates: covariates, history: history,
                mode: .naturalCycle, calendar: calendar
            ).reviews.map { $0.estimate?.result }
            if zip(reviews, reviews.dropFirst()).contains(where: { $0 == .difference && $1 == .difference }) {
                result.insert(outcome)
            }
        }
        return result
    }

    /// Cycle starts as day indices from 0: one more than the cycles, with lengths around the person's own.
    private static func starts(_ random: inout SeededGenerator) -> [Int] {
        let usual = Int.random(in: 26...32, using: &random)
        var result = [0]
        for _ in 0..<cycles { result.append(result[result.count - 1] + usual + Int.random(in: -3...3, using: &random)) }
        return result
    }

    /// Days without training or readings: a few stretches of one to three weeks.
    private static func breaks(days: Int, _ random: inout SeededGenerator) -> Set<Int> {
        var result: Set<Int> = []
        for _ in 0..<8 {
            let start = Int.random(in: 0..<days, using: &random)
            result.formUnion(start..<start + Int.random(in: 7...21, using: &random))
        }
        return result
    }

    private func covariates(
        starts: [Int], days: [CalendarDay], _ random: inout SeededGenerator
    ) -> CycleAdjustment.Covariates {
        var result = CycleAdjustment.Covariates()
        let blockStarts: [Int] = switch blocks {
        case .none: []
        case .alignedWithCycle: Array(starts.dropLast())
        case .independent: Array(stride(from: Int.random(in: 0..<28, using: &random), to: days.count, by: 28))
        }
        result.blocks = blockStarts.map {
            TrainingBlock(focus: .strength, start: days[$0], plannedWeeks: 4, isDeclared: true)
        }
        for (index, day) in days.enumerated() {
            var night = DailyMetrics(day: day)
            night.sleepSeconds = (420 + 45 * Self.normal(&random)) * 60
            result.metrics.append(night)
            if index % 2 == 0 {
                result.loads.append(SessionLoad(
                    day: day, discipline: .strength, minutes: Double.random(in: 30...90, using: &random),
                    effort: .recorded(5)
                ))
            }
        }
        return result
    }

    private func observations(
        _ outcome: CycleContrasts.Outcome, days: [CalendarDay], gaps: Gaps,
        covariates: CycleAdjustment.Covariates, _ random: inout SeededGenerator
    ) -> [CycleContrasts.Observation] {
        let (scale, every) = Self.sampling(of: outcome)
        let minimum = CyclePattern.minimumEffect(of: outcome)
        let injected = labels == .independent ? effect * minimum : 2 * minimum
        let windowDays = Set(gaps.effectStarts.dropFirst().flatMap { ($0 - CycleContrasts.windowDays)..<$0 })
        // Each block raises the value week by week, up to one minimum effect.
        let blockStarts = covariates.blocks.map { block in days.firstIndex(of: block.start) ?? 0 }
        let phase = Double.random(in: 0..<(2 * .pi), using: &random)
        let trend = Double.random(in: -3...3, using: &random) * minimum
        var autoregressive = Self.normal(&random)
        var offsets: [Int] = []
        var values: [Double] = []
        var block = 0
        for index in days.indices {
            autoregressive = correlation * autoregressive
                + (1 - correlation * correlation).squareRoot() * Self.normal(&random)
            while block < blockStarts.count, blockStarts[block] <= index { block += 1 }
            guard Int.random(in: 0..<every, using: &random) == 0, !gaps.breaks.contains(index) else { continue }
            var value = noise * scale * autoregressive
            if block > 0 {
                let week = (index - blockStarts[block - 1]) / 7
                value += minimum * Double(min(week, 3)) / 3
            }
            if drifts {
                value += trend * Double(index) / Double(days.count)
                    + minimum * sin(Double(index) / 60 + phase)
            }
            if labels != .independent || effect != 0, windowDays.contains(index) { value += injected }
            offsets.append(index)
            values.append(value)
        }
        if outcome == .symptomSeverity { values = values.map { min(3, max(0, ($0 + 1).rounded())) } }
        if labels == .shuffled { values.shuffle(using: &random) }
        return zip(offsets, values).map { index, value in
            CycleContrasts.Observation(
                id: "\(index)", startedAt: days[index].startDate(in: CycleFixture.calendar), day: days[index],
                value: value, pace: outcome == .runHeartRate ? 360 + 15 * Self.normal(&random) : nil
            )
        }
    }

    /// Day noise of one outcome, and one value every how many days on average.
    private static func sampling(of outcome: CycleContrasts.Outcome) -> (scale: Double, every: Int) {
        switch outcome {
        case .liftingRPE: (0.7, 2)
        case .reps: (1.5, 2)
        case .runHeartRate: (5, 3)
        case .restingHeartRate: (3, 1)
        // Whole severities from 0 to 3, rounded below.
        case .symptomSeverity: (0.8, 2)
        case .sleep: (45, 1)
        case .hrv: (15, 1)
        }
    }

    /// Box-Muller.
    private static func normal(_ random: inout SeededGenerator) -> Double {
        let radius = (-2 * log(Double.random(in: Double.leastNonzeroMagnitude..<1, using: &random))).squareRoot()
        return radius * cos(2 * .pi * Double.random(in: 0..<1, using: &random))
    }
}

/// SplitMix64, so that every run replays the same histories.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
