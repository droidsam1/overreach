import Analytics
import Domain
import Foundation
import Testing

struct RunningEfficiencyTrendTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 11, day: 20)

    private var runs: [RunActivity] {
        [35, 25, 15, 5].enumerated().map { index, daysAgo in
            let day = today.adding(days: -daysAgo, calendar: calendar)
            return RunActivity(
                id: String(index), source: .garmin, startedAt: day.startDate(in: calendar),
                durationSeconds: 1_850 - Double(index) * 55, distanceMeters: 5_000,
                averageHeartRate: 140, elevationGainMeters: 20, elevationLossMeters: 20
            )
        }
    }

    private func trend(
        _ runs: [RunActivity], temperatures: [RunActivity: Double] = [:]
    ) -> RunningEfficiencyTrend.Direction? {
        let linked = runs.map {
            PlannedRun(day: CalendarDay($0.startedAt, calendar: calendar), purpose: .easy,
                       completion: PlannedRunCompletion($0))
        }
        let eligible = RunningEfficiencyTrend.eligibleRuns(runs, schedule: linked, today: today, calendar: calendar)
        return RunningEfficiencyTrend.direction(for: eligible, temperatures: temperatures, calendar: calendar)
    }

    @Test func fourRunsMustSpanFourWeeks() {
        #expect(trend(Array(runs.dropLast())) == nil)
        var shortSpan = runs
        shortSpan[0].startedAt = today.adding(days: -32, calendar: calendar).startDate(in: calendar)
        #expect(trend(shortSpan) == nil)
    }

    @Test func rollingRoutesAreExcludedEvenWithZeroNetClimb() {
        var mixed = runs
        mixed[1].elevationGainMeters = 150
        mixed[1].elevationLossMeters = 150
        #expect(trend(mixed) == nil)
    }

    @Test func fasterAtTheSameHeartRateAndLowerHeartRateAtTheSamePace() {
        #expect(trend(runs) == .improving)
        let lowerHeartRate = runs.enumerated().map { index, run in
            var adjusted = run
            adjusted.durationSeconds = 1_800
            adjusted.averageHeartRate = 150 - Double(index) * 3
            return adjusted
        }
        #expect(trend(lowerHeartRate) == .improving)
    }

    @Test func recordedHeatDifferencePreventsComparisonEvenWithAnUnknownTemperature() throws {
        let activities = runs
        let first = try #require(activities.first)
        let last = try #require(activities.last)
        #expect(trend(activities, temperatures: [first: 13, last: 25]) == nil)
        #expect(trend(activities, temperatures: [first: 13, last: 17]) == .improving)
    }

    @Test func distancesMustMatchAndRunsMustBeLinkedAsEasy() {
        var mismatched = runs
        mismatched[1].distanceMeters = 7_000
        #expect(trend(mismatched) == nil)
        let hard = runs.map {
            PlannedRun(day: CalendarDay($0.startedAt, calendar: calendar), purpose: .race,
                       completion: PlannedRunCompletion($0))
        }
        #expect(RunningEfficiencyTrend.eligibleRuns(runs, schedule: hard, today: today, calendar: calendar).isEmpty)
    }

    @Test func reportsSteadyDecliningAndMixedChangesWithoutInferringFitness() {
        let steady = runs.map { run in
            var adjusted = run
            adjusted.durationSeconds = 1_800
            return adjusted
        }
        #expect(trend(steady) == .steady)
        let declining = runs.enumerated().map { index, run in
            var adjusted = run
            adjusted.durationSeconds = 1_650 + Double(index) * 55
            return adjusted
        }
        #expect(trend(declining) == .declining)
        let mixed = runs.enumerated().map { index, run in
            var adjusted = run
            adjusted.averageHeartRate = 150 - Double(index) * 5
            adjusted.durationSeconds = 1_650 + Double(index) * 55
            return adjusted
        }
        #expect(trend(mixed) == .mixed)
    }

    @Test func missingOrInvalidMetricsAndOutOfWindowRunsDoNotCount() {
        var missingHeartRate = runs
        missingHeartRate[1].averageHeartRate = nil
        #expect(trend(missingHeartRate) == nil)
        var missingTerrain = runs
        missingTerrain[1].elevationLossMeters = nil
        #expect(trend(missingTerrain) == nil)
        var invalid = runs
        invalid[1].averageHeartRate = .nan
        #expect(trend(invalid) == nil)
        var old = runs
        old[0].startedAt = today.adding(days: -84, calendar: calendar).startDate(in: calendar)
        #expect(trend(old) == nil)
        var future = runs
        future[3].startedAt = today.adding(days: 1, calendar: calendar).startDate(in: calendar)
        #expect(trend(future) == nil)
    }

    @Test func exactFourWeekSpanAndUnknownWeatherRemainUsable() {
        var boundary = runs
        boundary[0].startedAt = today.adding(days: -33, calendar: calendar).startDate(in: calendar)
        #expect(trend(boundary) == .improving)
        #expect(trend(boundary, temperatures: [boundary[0]: .nan]) == .improving)
        #expect(trend(boundary, temperatures: [boundary[0]: 10, boundary[3]: 15]) == .improving)
    }

    @Test func similarityBandsIncludeTheirBoundaries() {
        let samePace = runs.map { run in
            var adjusted = run
            adjusted.durationSeconds = 2_000
            return adjusted
        }
        for change in [-5.0, 5.0] {
            let boundary = samePace.enumerated().map { index, run in
                var adjusted = run
                adjusted.averageHeartRate = index < 2 ? 140 : 140 + change
                return adjusted
            }
            #expect(trend(boundary) == .steady)
        }
        for ratio in [0.97, 1.03] {
            let boundary = samePace.enumerated().map { index, run in
                var adjusted = run
                adjusted.durationSeconds *= index < 2 ? 1 : ratio
                return adjusted
            }
            #expect(trend(boundary) == .steady)
        }
    }
}
