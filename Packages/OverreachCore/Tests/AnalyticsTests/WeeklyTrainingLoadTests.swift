@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Weekly load across lifting, running and walking")
struct WeeklyTrainingLoadTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 12, day: 7)
    /// Average heart rate 134 uses 60 % of this reserve: an estimated effort of 6.
    private let reserve = HeartRateReserve(resting: 50, maximum: 190)
    /// Three sessions a week for four weeks: 3 in the last 7 days, 9 in the usual weeks.
    private let pattern = [0, -2, -4, -7, -9, -11, -14, -16, -18, -21, -23, -25]

    private func start(_ offset: Int, hour: Int) -> Date {
        today.adding(days: offset, calendar: calendar).startDate(in: calendar).addingTimeInterval(Double(hour) * 3_600)
    }

    private func lift(_ offset: Int, minutes: Double? = 60, rpe: Double? = 7) -> StrengthSession {
        let begin = start(offset, hour: 18)
        return StrengthSession(
            name: "Lift", startedAt: begin, endedAt: minutes.map { begin.addingTimeInterval($0 * 60) },
            sessionRPE: rpe
        )
    }

    private func run(
        _ offset: Int, minutes: Double = 40, heartRate: Double? = 134, source: DataSourceKind = .garmin,
        hour: Int = 7
    ) -> RunActivity {
        RunActivity(
            id: "\(source.rawValue)-\(offset)-\(hour)", source: source, startedAt: start(offset, hour: hour),
            durationSeconds: minutes * 60, distanceMeters: minutes * 170, averageHeartRate: heartRate
        )
    }

    private func comparison(
        strength: [StrengthSession] = [], runs: [RunActivity] = [], reserve: HeartRateReserve?? = nil,
        runEffortReports: [RunEffortReport] = [],
        walking: [EverydayMovement.WalkingLoad] = []
    ) -> WeeklyLoadComparison {
        let range = today.adding(days: Workload.usualStartOffset, calendar: calendar)...today
        let sessions = Workload.sessionLoads(
            strength: strength, runs: runs, reserve: reserve ?? self.reserve, runEffortReports: runEffortReports,
            in: range, calendar: calendar
        )
        return Workload.weeklyComparison(sessions: sessions, on: today, calendar: calendar, walking: walking)
    }

    @Test func strengthOnlyWeekMatchesTheUsualWeek() throws {
        let change = try #require(comparison(strength: pattern.map { lift($0) }).change)
        #expect(abs(change.ratio - 1) < 0.0001)
        #expect(change.lastWeek == 3 * 420)
        #expect(change.parts[.strength] == WeeklyLoadPart(lastWeek: 1_260, usualWeek: 1_260))
        #expect(change.parts[.running] == nil)
        #expect(!change.isPartlyEstimated)
    }

    @Test func runningOnlyWeekUsesHeartRateEffort() throws {
        let change = try #require(comparison(runs: pattern.map { run($0) }).change)
        // 40 min at an estimated effort of 6.
        #expect(abs(change.lastWeek - 3 * 240) < 0.0001)
        #expect(abs(change.ratio - 1) < 0.0001)
        #expect(change.parts[.strength] == nil)
        #expect(change.coverage?.lastWeek == WeeklyLoadCoverage.Window(sessions: 3, measured: 3))
    }

    @Test func hybridWeekAddsBothPartsAndKeepsThemApart() throws {
        let doubledRuns = pattern.map { run($0) } + [0, -2, -4].map { run($0, hour: 12) }
        let change = try #require(comparison(strength: pattern.map { lift($0) }, runs: doubledRuns).change)
        let strength = try #require(change.parts[.strength])
        let running = try #require(change.parts[.running])
        #expect(strength.ratio == 1)
        #expect(running.ratio.map { abs($0 - 2) < 0.0001 } == true)
        // (1260 + 1440) / (1260 + 720)
        #expect(abs(change.ratio - 2_700.0 / 1_980) < 0.0001)
    }

    @Test func aRunningVolumeSpikeRaisesTheDeloadSignal() throws {
        let runs = pattern.map { run($0) } + [0, -1, -2, -3, -4].map { run($0, minutes: 60, hour: 12) }
        let change = try #require(comparison(strength: pattern.map { lift($0) }, runs: runs).change)
        #expect(change.ratio > DeloadAdvisor.Settings().loadSpikeLimit)
        let proposalLoad = change.ratio
        // Before running counted, the same week read as usual.
        let strengthOnly = try #require(comparison(strength: pattern.map { lift($0) }).change)
        #expect(strengthOnly.ratio < DeloadAdvisor.Settings().loadSpikeLimit)
        #expect(proposalLoad > strengthOnly.ratio)
    }

    @Test func missingRPEOnOneSessionUsesTheTypicalEffortAndSaysSo() throws {
        var sessions = pattern.map { lift($0) }
        sessions[0] = lift(0, rpe: nil)
        let change = try #require(comparison(strength: sessions).change)
        // Imputed at the median RPE 7: not silently low.
        #expect(abs(change.ratio - 1) < 0.0001)
        #expect(change.isPartlyEstimated)
        #expect(change.coverage?.lastWeek == WeeklyLoadCoverage.Window(sessions: 3, measured: 2))
    }

    @Test func mostSessionsWithoutEffortSuppressTheComparison() {
        let sessions = pattern.enumerated().map { index, offset in lift(offset, rpe: index < 2 ? nil : 7) }
        #expect(comparison(strength: sessions) == .unavailable(.lowCoverage(measured: 1, sessions: 3)))
    }

    @Test func aSessionWithoutDurationCannotBeEstimated() {
        var sessions = pattern.map { lift($0) }
        sessions[1] = lift(-2, minutes: nil)
        #expect(comparison(strength: sessions) == .unavailable(.unestimated(.strength)))
    }

    @Test func aRunWithoutHeartRateTakesTheTypicalRunEffort() throws {
        var runs = pattern.map { run($0) }
        runs[0] = run(0, heartRate: nil)
        let change = try #require(comparison(runs: runs).change)
        #expect(abs(change.ratio - 1) < 0.0001)
        #expect(change.isPartlyEstimated)
    }

    @Test func runsWithoutAnyHeartRateReserveAreNotCountedAsZero() {
        let result = comparison(strength: pattern.map { lift($0) }, runs: pattern.map { run($0) }, reserve: .some(nil))
        #expect(result == .unavailable(.unestimated(.running)))
    }

    @Test func aRunRecordedByTwoSourcesCountsOnce() throws {
        let single = try #require(comparison(runs: pattern.map { run($0) }).change)
        let copies = pattern.map { run($0, source: .appleHealth) }
        let both = try #require(comparison(runs: pattern.map { run($0) } + copies).change)
        #expect(both == single)
    }

    @Test func aReportFromTheDuplicateOverridesHeartRateOnce() throws {
        let runs = pattern.map { run($0) }
        let duplicate = run(0, source: .appleHealth)
        let change = try #require(comparison(
            runs: runs + [duplicate], runEffortReports: [RunEffortReport(duplicate, sessionRPE: 9)]
        ).change)
        #expect(change.lastWeek == 40 * (9 + 6 + 6))
        #expect(change.coverage?.lastWeek == WeeklyLoadCoverage.Window(sessions: 3, measured: 3))
    }

    @Test func aSkippedRunKeepsItsHeartRateEstimate() throws {
        let runs = pattern.map { run($0) }
        let change = try #require(comparison(
            runs: runs, runEffortReports: [RunEffortReport(run(0), skipped: true)]
        ).change)
        #expect(change.lastWeek == 3 * 240)
    }

    @Test func recordedRunEffortWorksWithoutHeartRate() throws {
        let runs = pattern.map { run($0, heartRate: nil) }
        let reports = runs.map { RunEffortReport($0, sessionRPE: 7) }
        let change = try #require(comparison(runs: runs, reserve: .some(nil), runEffortReports: reports).change)
        #expect(change.lastWeek == 3 * 280)
        #expect(change.coverage?.lastWeek == WeeklyLoadCoverage.Window(sessions: 3, measured: 3))
    }

    @Test func extraWalkingIsStillCounted() throws {
        let walk = EverydayMovement.WalkingLoad(
            dailyLoad: DailyLoad(day: today, load: 60), extraMinutes: 120, baselineMinutes: 40
        )
        let change = try #require(comparison(strength: pattern.map { lift($0) }, walking: [walk]).change)
        #expect(change.walkingLastWeek == 60)
        #expect(change.lastWeek == 1_260 + 60)
    }

    @Test func noUsualWeekIsExplained() {
        #expect(comparison(strength: [lift(0)]) == .unavailable(.noUsualWeek))
    }

    @Test func runEffortIsTenTimesTheReserveFractionWithinBounds() throws {
        let reserve = try #require(self.reserve)
        #expect(Workload.runEffort(run(0, heartRate: 134), reserve: reserve) == 6)
        #expect(Workload.runEffort(run(0, heartRate: 200), reserve: reserve) == 10)
        #expect(Workload.runEffort(run(0, heartRate: 55), reserve: reserve) == 1)
        #expect(Workload.runEffort(run(0, heartRate: 45), reserve: reserve) == nil)
        #expect(HeartRateReserve(resting: 190, maximum: 60) == nil)
        #expect(HeartRateReserve.predictedMaximum(age: 40) == 180)
    }
}
