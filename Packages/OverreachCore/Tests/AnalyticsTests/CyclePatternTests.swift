import Analytics
import Domain
import Foundation
import Testing

@Suite("Personal cycle patterns")
struct CyclePatternTests {
    private let calendar = CycleFixture.calendar

    /// Sessions every other day of `count` cycles of 28 days, valued by their day of the cycle and cycle index.
    private func record(
        cycles count: Int, value: (_ dayOfCycle: Int, _ cycle: Int) -> Double
    ) -> (history: CycleHistory, observations: [CycleContrasts.Observation]) {
        let lengths = Array(repeating: 28, count: count)
        let starts = CycleFixture.starts(lengths, lastStart: -5)
        let observations = (0..<count).flatMap { cycle in
            stride(from: 1, to: 28, by: 2).map { day in
                observation(starts[cycle] + day, value(day, cycle), id: "\(cycle)-\(day)")
            }
        }
        return (CycleFixture.history(lengths), observations)
    }

    private func observation(_ offset: Int, _ value: Double, id: String) -> CycleContrasts.Observation {
        .init(
            id: id, startedAt: CycleFixture.day(offset).startDate(in: calendar),
            day: CycleFixture.day(offset), value: value
        )
    }

    private func adjusted(
        _ observations: [CycleContrasts.Observation], history: CycleHistory,
        covariates: CycleAdjustment.Covariates = .init(), outcome: CycleContrasts.Outcome = .liftingRPE
    ) -> [CycleContrasts.Observation]? {
        CycleAdjustment.adjusted(
            observations, outcome: outcome, covariates: covariates, history: history, mode: .naturalCycle,
            calendar: calendar
        )
    }

    private func contrasts(_ observations: [CycleContrasts.Observation], history: CycleHistory) -> [Double] {
        CycleContrasts.contrasts(of: observations, history: history, mode: .naturalCycle, calendar: calendar)
            .map(\.value)
    }

    private func pattern(
        _ observations: [CycleContrasts.Observation], history: CycleHistory,
        outcome: CycleContrasts.Outcome = .liftingRPE, mode: CycleTrackingMode = .naturalCycle
    ) -> CyclePattern.Pattern {
        CyclePattern.pattern(
            of: observations, outcome: outcome, covariates: .init(), history: history, mode: mode,
            calendar: calendar
        )
    }

    /// Noise that does not line up with the window.
    private func noise(_ day: Int, _ cycle: Int) -> Double { Double((day * 7 + cycle * 3) % 5 - 2) * 0.1 }

    @Test("a training block aligned with the window shows no effect")
    func alignedBlock() throws {
        // Effort climbs through 4-week blocks whose last week holds the window.
        let data = record(cycles: 9) { day, _ in 6 + Double(day / 7) }
        let starts = CycleFixture.starts(Array(repeating: 28, count: 9), lastStart: -5)
        let blocks = starts.dropLast().map {
            TrainingBlock(focus: .strength, start: CycleFixture.day($0), plannedWeeks: 4, isDeclared: true)
        }
        #expect(contrasts(data.observations, history: data.history).allSatisfy { $0 > 1 })
        let result = try #require(adjusted(
            data.observations, history: data.history, covariates: .init(blocks: blocks)
        ))
        let remaining = contrasts(result, history: data.history)
        #expect(remaining.count == 9)
        #expect(remaining.allSatisfy { abs($0) < 1e-6 })
    }

    @Test("weeks since the last deload stand in for a block and stop at 8")
    func trainingWeeks() throws {
        let deload = CycleFixture.day(-100)...CycleFixture.day(-94)
        let data = record(cycles: 3) { day, cycle in
            // Weeks since the deload, capped, of the same day as the observation.
            let offset = CycleFixture.starts([28, 28, 28], lastStart: -5)[cycle] + day
            return Double(min(8, (offset + 94) / 7))
        }
        let result = try #require(adjusted(
            data.observations, history: data.history, covariates: .init(deloads: [deload])
        ))
        #expect(result.allSatisfy { abs($0.value) < 1e-6 })
    }

    @Test("load of the previous 7 days and last night's sleep are removed")
    func loadAndSleep() throws {
        let data = record(cycles: 3) { _, _ in 0 }
        var metrics: [DailyMetrics] = []
        var loads: [SessionLoad] = []
        let observations = data.observations.enumerated().map { index, original in
            var night = DailyMetrics(day: original.day)
            night.sleepSeconds = Double(360 + index * 37 % 90) * 60
            metrics.append(night)
            let minutes = Double(30 + index * 13 % 40)
            loads.append(SessionLoad(
                day: original.day.adding(days: -1, calendar: calendar), discipline: .strength, minutes: minutes,
                effort: .recorded(5)
            ))
            return original
        }
        let valued = observations.map { original in
            var result = original
            let sleep = metrics.first { $0.day == original.day }?.sleepSeconds ?? 0
            let load = loads.filter {
                $0.day < original.day && $0.day >= original.day.adding(days: -7, calendar: calendar)
            }.reduce(0) { $0 + ($1.load ?? 0) }
            result.value = load / 1_000 - sleep / 10_000
            return result
        }
        let result = try #require(adjusted(
            valued, history: data.history, covariates: .init(loads: loads, metrics: metrics)
        ))
        #expect(result.allSatisfy { abs($0.value) < 1e-6 })
    }

    @Test("a term the window cannot be separated from gives no result")
    func varianceInflation() {
        let data = record(cycles: 3) { day, _ in Double(day) }
        let temperatures = Dictionary(uniqueKeysWithValues: data.observations.map { observation in
            let day = Int(observation.id.split(separator: "-")[1]) ?? 0
            return (observation.id, day >= 23 ? 30.0 : 10.0)
        })
        let covariates = CycleAdjustment.Covariates(temperatures: temperatures)
        #expect(adjusted(data.observations, history: data.history, covariates: covariates,
                         outcome: .runHeartRate) == nil)
        // Temperature is a term for runs only.
        #expect(adjusted(data.observations, history: data.history, covariates: covariates) != nil)
    }

    @Test("an unknown term leaves no observation out")
    func unknownTerm() throws {
        let data = record(cycles: 3, value: noise)
        var night = DailyMetrics(day: data.observations[0].day)
        night.sleepSeconds = 25_000
        let result = try #require(adjusted(
            data.observations, history: data.history, covariates: .init(metrics: [night])
        ))
        #expect(result.count == data.observations.count)
    }

    @Test("the three examples of the specification", arguments: [
        ([1.5, 1.6, 1.4, 1.5, 1.7, 1.3, 1.5, 1.6, 1.4], 0.8, 1.386, 0.138, CyclePattern.Result.difference),
        ([0.1, -0.2, 0, 0.1, -0.1, 0.2, -0.1, 0, 0.1, -0.1, 0, 0, 0.1], 0.4, 0.008, 0.056,
         CyclePattern.Result.noMeaningfulDifference),
        ([1.2, -0.8, 0.9, -0.4, 1.5, 0.1], 1.0, 0.260, 0.307, CyclePattern.Result.cannotTell)
    ])
    func table(
        contrasts: [Double], noise: Double, effect: Double, spread: Double, result: CyclePattern.Result
    ) throws {
        let estimate = try #require(CyclePattern.estimate(contrasts: contrasts, noise: noise, minimumEffect: 0.5))
        #expect(abs(estimate.effect - effect) < 0.001)
        #expect(abs(estimate.spread - spread) < 0.001)
        #expect(estimate.result == result)
    }

    @Test("reviews at 6, 9 and 13 cycles, then every 6")
    func reviewPoints() {
        #expect(CyclePattern.reviewPoints(upTo: 5).isEmpty)
        #expect(CyclePattern.reviewPoints(upTo: 8) == [6])
        #expect(CyclePattern.reviewPoints(upTo: 31) == [6, 9, 13, 19, 25, 31])
        #expect(CyclePattern.reviewPoints(upTo: 30).last == 25)
    }

    @Test("a result needs two reviews in a row that agree")
    func confirmation() {
        let outcome = CycleContrasts.Outcome.liftingRPE
        #expect(CyclePattern.confirmed([.difference], outcome: outcome) == nil)
        #expect(CyclePattern.confirmed([.cannotTell, .difference], outcome: outcome) == nil)
        #expect(CyclePattern.confirmed([.difference, nil], outcome: outcome) == nil)
        #expect(CyclePattern.confirmed([nil, nil], outcome: outcome) == nil)
        #expect(CyclePattern.confirmed([.difference, .difference], outcome: outcome) == .difference)
        #expect(CyclePattern.confirmed([.difference, .difference, .cannotTell], outcome: outcome) == nil)
    }

    @Test("an exploratory outcome is never labelled a difference")
    func exploratory() {
        #expect(CyclePattern.confirmed([.difference, .difference], outcome: .reps) == .cannotTell)
        #expect(CyclePattern.confirmed(
            [.noMeaningfulDifference, .noMeaningfulDifference], outcome: .reps
        ) == .noMeaningfulDifference)
    }

    @Test("a clear effect appears at the second review, not before")
    func effectShown() {
        let effect = { (day: Int, cycle: Int) in (day >= 23 ? 2 : 0) + noise(day, cycle) }
        let early = record(cycles: 8, value: effect)
        let one = pattern(early.observations, history: early.history)
        #expect(one.cycles == 8)
        #expect(one.reviews.map(\.cycles) == [6])
        #expect(one.reviews.first?.estimate?.result == .difference)
        #expect(one.shown == nil)
        let later = record(cycles: 9, value: effect)
        #expect(pattern(later.observations, history: later.history).shown == .difference)
    }

    @Test("each review reads only the cycles up to it")
    func walkForward() {
        let data = record(cycles: 9) { day, cycle in (day >= 23 && cycle < 6 ? 2 : 0) + noise(day, cycle) }
        let short = record(cycles: 6) { day, cycle in (day >= 23 ? 2 : 0) + noise(day, cycle) }
        let first = pattern(data.observations, history: data.history).reviews.first?.estimate
        let alone = pattern(short.observations, history: short.history).reviews.first?.estimate
        #expect(first?.result == alone?.result)
        #expect(abs((first?.effect ?? 0) - (alone?.effect ?? 1)) < 1e-9)
    }

    @Test("nothing outside a natural cycle")
    func gates() {
        let data = record(cycles: 9, value: noise)
        let result = pattern(data.observations, history: data.history, mode: .hormonalContraception)
        #expect(result.cycles == 0)
        #expect(result.reviews.isEmpty)
        #expect(result.shown == nil)
    }
}

@Suite("Recovery and symptom outcomes of cycle patterns")
struct CycleDailyOutcomeTests {
    private let calendar = CycleFixture.calendar

    private func metrics(
        _ offset: Int, source: DataSourceKind = .garmin, _ change: (inout DailyMetrics) -> Void
    ) -> DailyMetrics {
        var result = DailyMetrics(day: CycleFixture.day(offset), sources: [source])
        change(&result)
        return result
    }

    private func values(
        _ outcome: CycleContrasts.Outcome, _ record: CycleContrasts.Record
    ) -> [Double] {
        CycleContrasts.observations(record, calendar: calendar)[outcome, default: []].map(\.value)
    }

    @Test("resting heart rate and sleep keep the source with most days")
    func oneSource() {
        let days = [
            metrics(-3) { $0.restingHeartRate = 50; $0.sleepSeconds = 25_200 },
            metrics(-2) { $0.restingHeartRate = 52; $0.sleepSeconds = 27_000 },
            metrics(-1, source: .appleHealth) { $0.restingHeartRate = 70; $0.sleepSeconds = 18_000 },
            // Implausible.
            metrics(0) { $0.restingHeartRate = 400; $0.sleepSeconds = 0 }
        ]
        let record = CycleContrasts.Record(metrics: days)
        #expect(values(.restingHeartRate, record) == [50, 52])
        #expect(values(.sleep, record) == [420, 450])
    }

    @Test("HRV keeps one series, as 100 times its logarithm")
    func oneSeries() {
        let days = [
            metrics(-3) { $0.hrvRMSSDMs = 40 },
            metrics(-2, source: .appleHealth) { $0.hrvSDNNMs = 60; $0.hrvSDNNWindow = .daytime },
            metrics(-1, source: .appleHealth) { $0.hrvSDNNMs = 70; $0.hrvSDNNWindow = .daytime }
        ]
        #expect(values(.hrv, .init(metrics: days)) == [100 * log(60), 100 * log(70)])
    }

    @Test("symptom severity is the strongest symptom of a logged day, and cramps exclude nothing")
    func symptoms() {
        let logs = [
            CycleDayLog(day: CycleFixture.day(-4), symptoms: CycleSymptoms(cramps: 3, headache: 1)),
            CycleDayLog(day: CycleFixture.day(-3), symptoms: CycleSymptoms(fatigue: 0)),
            CycleDayLog(day: CycleFixture.day(-2), symptoms: CycleSymptoms()),
            CycleDayLog(day: CycleFixture.day(-1), symptoms: CycleSymptoms(bloating: 2))
        ]
        let sick = CheckIn(day: CycleFixture.day(-1), isSick: true)
        #expect(values(.symptomSeverity, .init(checkIns: [sick], logs: logs)) == [3, 0])
    }

    @Test("resting heart rate and symptoms are primary; sleep and HRV are exploratory")
    func roles() {
        let exploratory = CycleContrasts.Outcome.allCases.filter(CyclePattern.isExploratory)
        #expect(exploratory == [.reps, .sleep, .hrv])
        #expect(CycleContrasts.Outcome.allCases.map(CyclePattern.minimumEffect) == [0.5, 1, 3, 3, 1, 30, 10])
    }
}
