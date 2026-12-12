import Analytics
import Domain
import Foundation
import Testing

@Suite("Confirmed repeat easy-run effort")
struct EasyRunEffortComparisonTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 12)

    private func run(
        _ id: String, daysAgo: Int, kind: RunActivity.Kind? = .training, grade: Double? = nil,
        walking: Bool = false, source: DataSourceKind = .garmin
    ) -> RunActivity {
        let day = today.adding(days: -daysAgo, calendar: calendar)
        let laps = grade.map { [RunLap(distanceMeters: 5_000, durationSeconds: 1_800, elevationGainMeters: $0)] }
        return RunActivity(
            id: id, source: source, startedAt: day.startDate(in: calendar).addingTimeInterval(10 * 3_600),
            durationSeconds: 1_800, distanceMeters: 5_000,
            runWalk: walking ? RunWalkSplits(running: .init(distanceMeters: 4_000, durationSeconds: 1_400,
                                                             segments: 4),
                                             walking: .init(distanceMeters: 1_000, durationSeconds: 400,
                                                            segments: 4)) : nil,
            laps: laps, kind: kind
        )
    }

    private func report(
        _ run: RunActivity, _ rating: Double, protocolName: String? = "park loop", comparable: Bool = true,
        progressionComparable: Bool = true
    ) -> RunEffortReport {
        RunEffortReport(run, sessionRPE: rating, easyRunProtocol: protocolName,
                        conditionsComparable: comparable, progressionComparable: progressionComparable)
    }

    @Test func reportsTwoReferenceAndTwoRecentGroupsWithActualEffort() throws {
        let runs = (1...4).map { run("ref\($0)", daysAgo: 20 + $0) }
            + [run("recent1", daysAgo: 5), run("recent2", daysAgo: 2)]
        let reports = runs.enumerated().map { report($0.element, $0.offset < 4 ? 3 : 6) }
        let result = try #require(EasyRunEffortComparison.assess(
            runs: runs, reports: reports, today: today, calendar: calendar
        ))
        #expect(result.referenceMedian == 3)
        #expect(result.recentMedian == 6)
        #expect(result.reference.count == 4 && result.recent.count == 2)
        #expect(result.reference[0].rpe == 3)
        let coverage = EasyRunEffortComparison.assessWithCoverage(
            runs: runs, reports: reports, today: today, calendar: calendar
        )
        #expect(coverage.coverage == .comparable(reference: 4, recent: 2))
        #expect(coverage.comparison == result)
    }

    @Test func requiresExplicitGroupingEnoughCoverageAndARecentComparison() {
        let runs = (1...4).map { run("ref\($0)", daysAgo: 20 + $0) }
            + [run("recent1", daysAgo: 5), run("recent2", daysAgo: 2)]
        let unconfirmed = runs.map { report($0, 3, protocolName: nil) }
        #expect(EasyRunEffortComparison.assess(
            runs: runs, reports: unconfirmed, today: today, calendar: calendar
        ) == nil)
        let unconfirmedConditions = runs.map { report($0, 3, comparable: false) }
        #expect(EasyRunEffortComparison.assess(
            runs: runs, reports: unconfirmedConditions, today: today, calendar: calendar
        ) == nil)
        #expect(EasyRunEffortComparison.assess(
            runs: Array(runs.dropLast()), reports: [], today: today, calendar: calendar
        ) == nil)
        let sparse = EasyRunEffortComparison.assessWithCoverage(
            runs: runs, reports: Array(runs.prefix(5)).map { report($0, 3) }, today: today, calendar: calendar
        )
        #expect(sparse.coverage == .insufficient(reference: 4, recent: 1))
        #expect(sparse.comparison == nil)
        let stale = runs.map { report($0, 3) }
        let oldRuns = runs.map { old in
            var value = old
            value.startedAt = today.adding(days: -30, calendar: calendar).startDate(in: calendar)
            return value
        }
        #expect(EasyRunEffortComparison.assess(
            runs: oldRuns, reports: stale, today: today, calendar: calendar
        ) == nil)
    }

    @Test func skipsDuplicatesMissingOrEstimatedEffortAndUnknownConditions() throws {
        let reference = (1...4).map { run("ref\($0)", daysAgo: 20 + $0) }
        let recent = [run("recent1", daysAgo: 5), run("recent2", daysAgo: 2)]
        let runs = reference + recent
        let reports = runs.enumerated().map { index, item in report(item, index < 4 ? 3 : 6) }
        let copy = run("copy", daysAgo: 2, source: .appleHealth)
        let duplicateReport = report(copy, 10)
        let unique = runs + [copy]
        let result = try #require(EasyRunEffortComparison.assess(
            runs: unique, reports: reports + [duplicateReport], today: today, calendar: calendar
        ))
        #expect(result.recent.count == 2)
        let mismatchedOnly = EasyRunEffortComparison.assessWithCoverage(
            runs: runs, reports: reports.filter { $0.activityID != "recent2" } + [duplicateReport],
            today: today, calendar: calendar
        )
        #expect(mismatchedOnly.coverage == .insufficient(reference: 4, recent: 1))
        #expect(EasyRunEffortComparison.assess(
            runs: runs, reports: reports.filter { $0.validRPE != 6 }, today: today, calendar: calendar
        ) == nil)
    }

    @Test func excludesIntervalsWalkingAndChangedTreadmillGrade() {
        let reference = (1...4).map { run("ref\($0)", daysAgo: 20 + $0, grade: 50) }
        let recent = [run("recent1", daysAgo: 5, kind: .treadmill, grade: 50),
                      run("recent2", daysAgo: 2, kind: .treadmill, grade: 150)]
        let mixed = reference + recent
        #expect(EasyRunEffortComparison.assess(
            runs: mixed, reports: mixed.map { report($0, 8) }, today: today, calendar: calendar
        ) == nil)
        let intervals = run("interval", daysAgo: 2, kind: .training, walking: true)
        #expect(EasyRunEffortComparison.assess(
            runs: [intervals], reports: [report(intervals, 9)], today: today, calendar: calendar
        ) == nil)
        let race = run("race", daysAgo: 2, kind: .race)
        #expect(EasyRunEffortComparison.assess(
            runs: [race], reports: [report(race, 9)], today: today, calendar: calendar
        ) == nil)
        let progression = mixed.map { report($0, 8, progressionComparable: false) }
        #expect(EasyRunEffortComparison.assess(
            runs: mixed, reports: progression, today: today, calendar: calendar
        ) == nil)
    }
}
