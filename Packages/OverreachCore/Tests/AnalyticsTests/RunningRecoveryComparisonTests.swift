import Analytics
import Domain
import Foundation
import Testing

@Suite
struct RunningRecoveryComparisonTests {
    typealias Comparison = RunningRecoveryComparison
    private let calendar = Calendar(identifier: .gregorian)

    @Test func reportsCountsAndDispersionForMatchedRecoveryStates() throws {
        let result = evaluate(history())
        #expect(result.discovery.pairs == 12)
        #expect(result.heldOut.pairs == 6)
        #expect(result.discovery.exclusions[.unfamiliar] == 2)
        let spread = try #require(result.heldOut.speedDifferences)
        #expect(abs(spread.median - (3_000.0 - 3_150) / 1_200) < 0.000_1)
        #expect(spread.range.lowerBound == spread.range.upperBound)
    }

    @Test func abstainsBelowThePairFloor() {
        let result = evaluate(Array(history().dropLast(2)))
        #expect(result.heldOut.pairs == 5)
        #expect(result.discovery.speedDifferences == nil)
        #expect(result.heldOut.speedDifferences == nil)
    }

    @Test(arguments: [
        ("interrupted", Comparison.Exclusion.interrupted), ("stale", .reading), ("effort", .effort),
        ("hot", .hot), ("weather", .weather), ("context", .context), ("unconfirmed", .unconfirmed),
        ("late", .reading), ("middle", .outsideContrast), ("route", .unfamiliar), ("sensor", .unfamiliar),
    ])
    func excludesUncomparableRuns(change: String, reason: Comparison.Exclusion) {
        var runs = history()
        runs[runs.count - 1] = observation(index: runs.count - 1, change: change)
        let result = evaluate(runs)
        #expect(result.heldOut.exclusions[reason] == 1)
        #expect(result.heldOut.pairs == 5)
    }

    @Test func countsACrossSourceCopyOnce() {
        let original = history()
        let run = original[original.count - 1].run
        var copy = run
        copy.source = .appleHealth
        let duplicate = Comparison.Observation(
            run: copy, report: RunEffortReport(copy), context: nil, contextEligible: true,
            temperatureCelsius: 12, readings: []
        )
        let result = evaluate(original + [duplicate])
        #expect(result.heldOut.exclusions[.duplicate] == 1)
        #expect(result.heldOut.pairs == 6)
    }

    @Test func comparesSpeedAtComparableHeartRate() throws {
        let result = evaluate(history(), anchor: .heartRate)
        let spread = try #require(result.discovery.speedDifferences)
        #expect(abs(spread.median - (1_000.0 / 360 - 1_000.0 / 340)) < 0.000_1)
    }

    @Test(arguments: [
        (Comparison.Anchor.effort, "duration", 1_380.0, 6), (.effort, "duration", 1_381, 5),
        (.effort, "temperature", 17, 6), (.effort, "temperature", 17.1, 5),
        (.effort, "effort", 4.5, 6), (.effort, "effort", 5, 5),
        (.heartRate, "heartRate", 145, 6), (.heartRate, "heartRate", 146, 5),
    ])
    func matchesOnlyWithinTolerances(anchor: Comparison.Anchor, field: String, value: Double, pairs: Int) {
        var runs = history()
        runs[37] = observation(index: 37, overrides: [field: value])
        #expect(evaluate(runs, anchor: anchor).heldOut.pairs == pairs)
    }

    @Test(arguments: [(16, 1), (17, 0)])
    func matchesAtMostFourteenDaysApart(referenceDay: Int, pairs: Int) {
        let runs = [
            observation(index: 0), observation(index: 1), observation(index: 2),
            observation(index: 3, overrides: ["day": Double(referenceDay)]),
        ]
        #expect(evaluate(runs).discovery.pairs == pairs)
    }

    @Test(arguments: [(49, 13, 6), (50, 12, 6), (51, 12, 7)])
    func leavesTheSplitDayOut(extraDay: Int, discovery: Int, heldOut: Int) {
        let extra = observation(index: 38, overrides: ["day": Double(extraDay)])
        let result = evaluate(history() + [extra])
        #expect(result.discovery.eligibleExposed == discovery)
        #expect(result.heldOut.eligibleExposed == heldOut)
    }

    @Test func reportsTheMedianAndRangeOfUnequalDifferences() throws {
        var runs = history()
        for (step, index) in stride(from: 27, to: 38, by: 2).enumerated() {
            runs[index] = observation(index: index, overrides: ["distance": 3_150 + 12 * Double(step)])
        }
        let spread = try #require(evaluate(runs).heldOut.speedDifferences)
        #expect(abs(spread.median + 0.15) < 0.000_1)
        #expect(abs(spread.range.lowerBound + 0.175) < 0.000_1)
        #expect(abs(spread.range.upperBound + 0.125) < 0.000_1)
    }

    @Test func pairsOnlyWithinACyclePhaseWithoutRestartingFamiliarity() {
        var runs = history()
        runs[37] = observation(index: 37, cyclePhase: "luteal")
        let result = evaluate(runs)
        #expect(result.heldOut.pairs == 5)
        #expect(result.heldOut.exclusions[.unfamiliar] == nil)
    }

    @Test func keepsATimeTrialMarkFromTheDroppedCopy() {
        let original = history()
        var copy = original[37].run
        copy.source = .appleHealth
        copy.isTimeTrial = true
        let duplicate = Comparison.Observation(
            run: copy, report: RunEffortReport(copy), context: nil, contextEligible: true,
            temperatureCelsius: 12, readings: []
        )
        let result = evaluate(original + [duplicate])
        #expect(result.heldOut.exclusions[.unconfirmed] == 1)
        #expect(result.heldOut.pairs == 5)
    }

    private func evaluate(
        _ observations: [Comparison.Observation], anchor: Comparison.Anchor = .effort
    ) -> Comparison.Evaluation {
        Comparison.evaluate(
            observations,
            contract: .init(anchor: anchor, signal: .sleepHours, source: "garmin",
                            exposed: 0...6, reference: 7...10),
            through: day(80).startDate(in: calendar), split: day(50), calendar: calendar
        )
    }

    /// Two familiarisation runs, 12 pairs before the split and 6 after it.
    private func history() -> [Comparison.Observation] {
        (0..<38).map { observation(index: $0) }
    }

    private func day(_ offset: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: 1, day: 1).adding(days: offset, calendar: calendar)
    }

    private func observation(
        index: Int, change: String = "", overrides: [String: Double] = [:], cyclePhase: String? = nil
    ) -> Comparison.Observation {
        let date = day(overrides["day"].map(Int.init) ?? (index < 26 ? index : index + 30))
        let duration = overrides["duration"] ?? 1_200
        let short = index.isMultiple(of: 2)
        let start = date.startDate(in: calendar).addingTimeInterval(36_000)
        let run = RunActivity(
            id: "run-\(index)", source: .garmin, startedAt: start, durationSeconds: duration,
            distanceMeters: overrides["distance"] ?? (short ? 3_000 : 3_150),
            elapsedSeconds: change == "interrupted" ? 1_500 : duration,
            kind: .training
        )
        let report = RunEffortReport(
            run, sessionRPE: change == "effort" ? nil : overrides["effort"] ?? 4, easyRunProtocol: "Loop",
            conditionsComparable: change != "unconfirmed", progressionComparable: true
        )
        let sensor = change == "sensor" ? "wrist" : "strap"
        let segment = ComparableRunningHeartRate.Segment(
            run: run, offsetSeconds: 600, durationSeconds: 300,
            paceSecondsPerKilometer: short ? 360...360 : 340...340, gradePercent: 0...1,
            heartRateBPM: overrides["heartRate"] ?? 140, heartRateCoverage: 0.95,
            sensorID: sensor, conditionsID: "mild",
            isSubmaximal: true, hasPauses: false
        )
        let hours: Double = change == "middle" ? 6.5 : short ? 5 : 8
        let readingDay = change == "stale" ? date.adding(days: -1, calendar: calendar) : date
        let reading = Comparison.Reading(
            signal: .sleepHours, value: hours, day: readingDay,
            availableAt: start.addingTimeInterval(change == "late" ? 60 : -3_600), source: "garmin"
        )
        return Comparison.Observation(
            run: run, report: report,
            context: .init(
                route: change == "route" ? "Hill" : "Park", sensorID: sensor, phase: "base", cyclePhase: cyclePhase
            ),
            contextEligible: change != "context",
            temperatureCelsius: change == "weather"
                ? nil : overrides["temperature"] ?? (change == "hot" ? 30 : 12),
            segment: segment, readings: [reading]
        )
    }
}
