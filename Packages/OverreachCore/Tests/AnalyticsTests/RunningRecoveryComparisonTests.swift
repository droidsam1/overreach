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

    private func observation(index: Int, change: String = "") -> Comparison.Observation {
        let date = day(index < 26 ? index : index + 30)
        let short = index.isMultiple(of: 2)
        let start = date.startDate(in: calendar).addingTimeInterval(36_000)
        let run = RunActivity(
            id: "run-\(index)", source: .garmin, startedAt: start, durationSeconds: 1_200,
            distanceMeters: short ? 3_000 : 3_150, elapsedSeconds: change == "interrupted" ? 1_500 : 1_200,
            kind: .training
        )
        let report = RunEffortReport(
            run, sessionRPE: change == "effort" ? nil : 4, easyRunProtocol: "Loop",
            conditionsComparable: change != "unconfirmed", progressionComparable: true
        )
        let sensor = change == "sensor" ? "wrist" : "strap"
        let segment = ComparableRunningHeartRate.Segment(
            run: run, offsetSeconds: 600, durationSeconds: 300,
            paceSecondsPerKilometer: short ? 360...360 : 340...340, gradePercent: 0...1,
            heartRateBPM: 140, heartRateCoverage: 0.95, sensorID: sensor, conditionsID: "mild",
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
            context: .init(route: change == "route" ? "Hill" : "Park", sensorID: sensor, phase: "base"),
            contextEligible: change != "context",
            temperatureCelsius: change == "weather" ? nil : change == "hot" ? 30 : 12,
            segment: segment, readings: [reading]
        )
    }
}
