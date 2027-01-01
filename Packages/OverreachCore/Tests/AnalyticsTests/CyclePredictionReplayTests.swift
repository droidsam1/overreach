import Foundation
import Testing

@testable import Analytics

@Suite("Replay of next-period predictions")
struct CyclePredictionReplayTests {
    private typealias Replay = CyclePredictionReplay
    private typealias Fixture = CycleFixture

    /// A local corpus file; see `CyclePredictionCorpus` for the format. Never committed. In Docker, mount the file
    /// and pass the variable with `docker run -e`.
    private static let corpusPath = ProcessInfo.processInfo.environment["CYCLE_REPLAY_CORPUS"]

    @Test(arguments: [(28, 0.0), (30, 2.0), (25, 3.0)])
    func crpsOfAPointMassIsTheDistance(actual: Int, expected: Double) {
        #expect(Replay.Distribution(first: 28, masses: [1]).crps(actual: actual) == expected)
    }

    /// Half on 28 and half on 29. At 32: 0.25 on day 28, then 1 on days 29 to 31. At 26: 1 on days 26 and 27, then
    /// 0.25 on day 28. At 28: 0.25.
    @Test(arguments: [(32, 3.25), (26, 2.25), (28, 0.25), (29, 0.25)])
    func crpsInsideAndOutsideTheSupport(actual: Int, expected: Double) {
        let distribution = Replay.Distribution(first: 28, masses: [0.5, 0.5])
        #expect(abs(distribution.crps(actual: actual) - expected) < 1e-12)
    }

    @Test func crpsCountsTheGapBetweenTwoPoints() {
        let distribution = Replay.Distribution(first: 28, masses: [0.5, 0, 0.5])
        #expect(abs(distribution.crps(actual: 29) - 0.5) < 1e-12)
    }

    @Test func theBaselineModelHasTheShownDaysOfTheDistribution() throws {
        let shipped = try #require(CycleLengthDistribution(lengths: [28, 30, 29], age: nil))
        let earlier = Replay.Woman(days: [28, 30, 29]).lengths
        let replayed = try #require(Replay.unconditioned.forecast(earlier, nil, 0))
        #expect(replayed.shownDays == shipped.shownDays)
        #expect(Replay.elapsedDay.forecast(earlier, nil, 0)?.masses == replayed.masses)
        let later = try #require(Replay.elapsedDay.forecast(earlier, nil, 28))
        #expect(later.shownDays.lowerBound >= 28)
    }

    @Test func aMissedLogIsNeitherScoredNorUsed() {
        let cycles = Replay.scoredCycles(Replay.Woman(days: [28, 60, 29, 30]))
        #expect(cycles.map(\.actual) == [29, 30])
        // A model still sees the flagged length; the baselines drop it.
        #expect(cycles.map { $0.earlier.map(\.days) } == [[28, 60], [28, 60, 29]])
        #expect(cycles.map { CycleHistory.usableDays($0.earlier) } == [[28], [28, 29]])
    }

    @Test func aCycleNeedsAnEarlierUsableLength() {
        #expect(Replay.scoredCycles(Replay.Woman(days: [])).isEmpty)
        #expect(Replay.scoredCycles(Replay.Woman(days: [28])).isEmpty)
        #expect(Replay.scoredCycles(Replay.Woman(days: [28, 29])).map(\.actual) == [29])
    }

    /// The second cycle starts this year, the third in the next one.
    @Test func cyclesFromAgeFiftyAreNotScored() {
        let days = [28, 29, 30]
        let year = Fixture.today.year
        #expect(Replay.scoredCycles(Replay.Woman(days: days, birthYear: year - 50)).isEmpty)
        #expect(Replay.scoredCycles(Replay.Woman(days: days, birthYear: year - 49)).map(\.actual) == [29])
        #expect(Replay.scoredCycles(Replay.Woman(days: days, birthYear: year - 48)).map(\.actual) == [29, 30])
    }

    @Test func itScoresAsManyCyclesAsThePredictionScore() {
        let lengths = [28, 31, 58, 27, 29, 30, 52, 28]
        let score = NextPeriodPrediction.score(history: Fixture.history(lengths), birthYear: nil)
        #expect(Replay.scoredCycles(Replay.Woman(days: lengths)).count == score.scored)
    }

    @Test(arguments: [(13, [0]), (27, [0, 14]), (28, [0, 14, 28]), (35, [0, 14, 28, 35])])
    func laterForecastsStopWhenThePeriodHasStarted(actual: Int, days: [Int]) {
        #expect(Replay.ScoredCycle(actual: actual, earlier: [], age: nil).forecastDays == days)
    }

    @Test func theBootstrapIsSeededAndBracketsTheMean() {
        let values = (0..<60).map { Double($0 % 7) - 3.5 }
        let mean = values.reduce(0, +) / Double(values.count)
        let interval = Replay.bootstrapInterval(values)
        #expect(interval == Replay.bootstrapInterval(values))
        #expect(interval.contains(mean))
        #expect(interval.lowerBound < interval.upperBound)
    }

    /// The same model twice differs by nothing; a model that knows the answer to within a day is clearly better.
    @Test func theIntervalTellsABetterModelFromAnIdenticalOne() throws {
        let women = Array(CyclePredictionCohort.regular.women().prefix(40))
        let same = try #require(
            Replay.report(cohort: "same", women: women, models: [Replay.unconditioned, Replay.unconditioned])
        )
        let identical = try #require(same.comparisons.first)
        #expect(identical.interval == 0...0)
        #expect(!identical.verdict.isCRPSBetter)

        let narrow = Replay.Model(name: "narrow") { earlier, _, _ in
            let median = CycleHistory.median(CycleHistory.usableDays(earlier))
            return Replay.Distribution(first: Int(median), masses: [1])
        }
        let vague = Self.vague("vague")
        let better = try #require(Replay.report(cohort: "better", women: women, models: [vague, narrow]))
        let comparison = try #require(better.comparisons.first)
        #expect(comparison.interval.upperBound < 0)
        #expect(comparison.interval.contains(comparison.meanDifference))
    }

    private static func vague(_ name: String) -> Replay.Model {
        Replay.Model(name: name) { _, _, _ in
            Replay.Distribution(first: 10, masses: Array(repeating: 1.0 / 81, count: 81))
        }
    }

    private static func point(_ name: String, at day: Int) -> Replay.Model {
        Replay.Model(name: name) { _, _, _ in Replay.Distribution(first: day, masses: [1]) }
    }

    /// Every forecast is 29 days. The first woman's cycle of 30 has forecasts on days 0, 14 and 28 (CRPS 1 each), her
    /// cycle of 27 on days 0 and 14 (2 each): 7 / 5. The second woman's cycle of 29 has three, all 0. Pooled over the
    /// three cycles: one is covered; the errors are 1, 2 and 0; those of the median of the earlier lengths
    /// (28, 29 and 28) are 2, 2 and 1.
    @Test func aWorkedExampleOfTheReplay() throws {
        let women = [[28, 30, 27], [28, 29]].map { Replay.scoredCycles(Replay.Woman(days: $0)) }
        let result = try #require(Replay.replay(Self.point("29", at: 29), women: women))
        #expect(result.scored == 3)
        #expect(result.crpsByWoman == [7.0 / 5, 0])
        #expect(result.crps == 0.7)
        #expect(result.coverage == 1.0 / 3)
        #expect(result.error == 1)
        #expect(result.medianError == 5.0 / 3)
    }

    /// Ten women with ten scored cycles each, eight of 28 days and two of 33: a point at 28 covers 80 % and errs as
    /// much as the median of 6, so it beats the vague model.
    @Test func theReferenceMovesOnlyToAModelThatBeats() throws {
        let days = [28, 28, 28, 28, 33, 28, 28, 28, 28, 33, 28]
        let women = Array(repeating: Replay.Woman(days: days), count: 10)
        let references = { (models: [Replay.Model]) in
            Replay.report(cohort: "reference", women: women, models: models)?.comparisons.map(\.reference)
        }
        let narrow = Self.point("narrow", at: 28)
        #expect(references([Self.vague("vague"), narrow, Self.vague("last")]) == ["vague", "narrow"])
        #expect(references([Self.vague("vague"), Self.vague("same"), narrow]) == ["vague", "vague"])
    }

    @Test(arguments: [
        (-0.01, 0.80, 2.0, true), (0.0, 0.80, 2.0, false),
        (-0.01, 0.77, 2.0, true), (-0.01, 0.769, 2.0, false),
        (-0.01, 0.86, 2.0, true), (-0.01, 0.861, 2.0, false),
        (-0.01, 0.80, 2.09, true), (-0.01, 0.80, 2.11, false),
    ])
    func theVerdictNeedsAllThree(upper: Double, coverage: Double, error: Double, beats: Bool) {
        let verdict = Replay.verdict(difference: -1...upper, coverage: coverage, error: error, medianError: 2)
        #expect(verdict.beats == beats)
    }

    @Test("synthetic cohorts")
    func syntheticCohorts() throws {
        var tables: [String] = []
        for cohort in CyclePredictionCohort.all {
            let report = try #require(Replay.report(cohort: cohort.name, women: cohort.women()))
            tables.append(report.table)
            guard cohort.name == CyclePredictionCohort.matched.name else { continue }
            // The data here are as the model assumes, so removing the days already passed helps.
            let baseline = try #require(report.results.first?.result)
            #expect(report.comparisons.first?.verdict.isCRPSBetter == true)
            // Coverage sits on ADR-0078's upper bound: the 10th to 90th percentile in whole days includes both ends,
            // so it holds more than 80 % even here. Which side of the bound one draw falls on is chance, so the test
            // asserts the distance to it and leaves the verdict to the table.
            #expect(abs(baseline.coverage - Replay.coverageBand.upperBound) < 0.01)
        }
        print("Cycle prediction replay\n" + tables.joined(separator: "\n"))
    }

    @Test func theCorpusFormatHasOneWomanPerLine() throws {
        let women = try CyclePredictionCorpus.women("# invented\n28,29, 30\n\n31,27 # a note\r\n26\n")
        #expect(women.map { $0.lengths.map(\.days) } == [[28, 29, 30], [31, 27], [26]])
        #expect(women.allSatisfy { $0.birthYear == nil })
        #expect(throws: CyclePredictionCorpus.InvalidLine(number: 2)) {
            try CyclePredictionCorpus.women("28,29\n28,,30")
        }
    }

    @Test func theCorpusFormatTakesAnOptionalAge() throws {
        let women = try CyclePredictionCorpus.women("31: 28,29,30\n28,29\n 49 :27, 28 # a note")
        #expect(women.map { $0.lengths.map(\.days) } == [[28, 29, 30], [28, 29], [27, 28]])
        #expect(women.map(\.birthYear) == [Fixture.birthYear(age: 31), nil, Fixture.birthYear(age: 49)])
        for line in ["x: 28", "0: 28", ": 28", "31.5: 28", "31:", "31: 28: 29"] {
            #expect(throws: CyclePredictionCorpus.InvalidLine(number: 1), "\(line)") {
                try CyclePredictionCorpus.women(line)
            }
        }
    }

    @Test("local corpus", .enabled(if: corpusPath != nil))
    func localCorpus() throws {
        let path = try #require(Self.corpusPath)
        let women = try CyclePredictionCorpus.women(String(contentsOfFile: path, encoding: .utf8))
        let report = try #require(Replay.report(cohort: "local corpus", women: women))
        print("Cycle prediction replay\n" + report.table)
    }
}
