import Analytics
import Domain
import Foundation
import Testing

@Suite("Running intensities and plan review")
struct RunningIntensityTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 20)

    private func run(
        daysAgo: Int, meters: Double = 5_000, seconds: Double = 1_500, kind: RunActivity.Kind? = nil,
        loss: Double? = nil, timeTrial: Bool? = nil
    ) -> RunActivity {
        let start = today.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
        return RunActivity(id: "\(daysAgo)-\(meters)", source: .garmin, startedAt: start, durationSeconds: seconds,
                           distanceMeters: meters, elevationLossMeters: loss, kind: kind, isTimeTrial: timeTrial)
    }

    private func planned(
        _ days: Int, _ purpose: PlannedRun.Purpose = .easy, minutes: Int? = 30
    ) -> PlannedRun {
        PlannedRun(day: today.adding(days: days, calendar: calendar), purpose: purpose, durationMinutes: minutes)
    }

    private func estimate(_ runs: [RunActivity], schedule: [PlannedRun] = []) -> RunningIntensity.Estimate? {
        RunningIntensity.estimate(runs: runs, schedule: schedule, today: today, calendar: calendar)
    }

    private func findings(_ schedule: [PlannedRun], target: CalendarDay? = nil) -> [RunningPlanReview.Finding] {
        RunningPlanReview.findings(schedule: schedule, targetDate: target, today: today, calendar: calendar)
    }

    @Test func aNoviceWithOnlyEasyRunsGetsNoEstimate() {
        #expect(estimate((1...8).map { run(daysAgo: $0 * 3, seconds: 2_100) }) == nil)
    }

    @Test func aLinkedFiveKilometreRaceGivesOrderedPaces() throws {
        let race = run(daysAgo: 10)
        let entry = PlannedRun(day: today.adding(days: -10, calendar: calendar), purpose: .race,
                               completion: PlannedRunCompletion(race))
        let found = try #require(estimate([race], schedule: [entry]))
        #expect(found.confidence == .recentRace)

        let targets = RunningIntensity.targets(for: found, goal: nil)
        #expect(targets.map(\.zone) == [.easy, .threshold, .interval])
        #expect(targets[0].paceSecondsPerKm.lowerBound > targets[1].paceSecondsPerKm.upperBound)
        #expect(targets[1].paceSecondsPerKm.lowerBound > targets[2].paceSecondsPerKm.lowerBound)
        #expect((310...320).contains(targets[1].paceSecondsPerKm.lowerBound / 0.98))
    }

    /// A third-party VDOT calculator gives a 20:00 5 km easy 5:06–5:28, threshold 4:16 and intervals 3:55 /km.
    @Test func pacesStayCloseToAPublishedVDOTExample() throws {
        let found = try #require(estimate([run(daysAgo: 7, seconds: 1_200, kind: .race)]))
        let targets = RunningIntensity.targets(for: found, goal: nil)
        #expect(abs(targets[0].paceSecondsPerKm.lowerBound - 306) <= 2)
        #expect(abs(targets[1].paceSecondsPerKm.lowerBound / 0.98 - 256) <= 3)
        #expect(targets[2].paceSecondsPerKm.contains(235))
    }

    @Test func noisyRecordingsAreNotReadAsRaces() {
        let jump = run(daysAgo: 3, seconds: 600, kind: .race)
        let downhill = run(daysAgo: 4, kind: .race, loss: 200)
        let stale = run(daysAgo: 90, kind: .race)
        #expect(estimate([jump, downhill, stale]) == nil)
        #expect(estimate([run(daysAgo: 60, kind: .race)])?.confidence == .olderRace)
    }

    @Test func aMarkedTwelveMinuteRunCountsLikeARace() throws {
        let trial = run(daysAgo: 5, meters: 3_000, seconds: 720, timeTrial: true)
        let found = try #require(estimate([trial]))
        let race = try #require(estimate([run(daysAgo: 5, meters: 3_000, seconds: 720, kind: .race)]))
        #expect(found.isTimeTrial && !race.isTimeTrial)
        #expect(found.distanceMeters == 3_000 && found.seconds == 720 && found.confidence == .recentRace)
        #expect(found.predictedSeconds(for: 5_000) == race.predictedSeconds(for: 5_000))
        let zones = RunningIntensity.targets(for: found, goal: nil)
        #expect(zones == RunningIntensity.targets(for: race, goal: nil))
        #expect(zones.map(\.zone) == [.easy, .threshold, .interval])
        // A run that is not marked stays a training run.
        #expect(estimate([run(daysAgo: 5, meters: 3_000, seconds: 720)]) == nil)
        #expect(estimate([run(daysAgo: 5, meters: 3_000, seconds: 720, timeTrial: false)]) == nil)
    }

    @Test func aMarkedRunTooShortTooLongOrDownhillIsNotUsed() {
        #expect(estimate([run(daysAgo: 5, meters: 1_400, seconds: 720, timeTrial: true)]) == nil)
        #expect(estimate([run(daysAgo: 5, meters: 22_000, seconds: 7_200, timeTrial: true)]) == nil)
        #expect(estimate([run(daysAgo: 5, meters: 3_000, seconds: 720, loss: 150, timeTrial: true)]) == nil)
        #expect(estimate([run(daysAgo: 5, meters: 3_000, seconds: 300, timeTrial: true)]) == nil)
        #expect(estimate([run(daysAgo: 5, meters: 1_500, seconds: 600, timeTrial: true)]) != nil)
    }

    @Test func aMarkedRunOlderThanTheWindowIsNotUsed() {
        #expect(estimate([run(daysAgo: 85, meters: 3_000, seconds: 720, timeTrial: true)]) == nil)
        #expect(estimate([run(daysAgo: 84, meters: 3_000, seconds: 720, timeTrial: true)])?.confidence == .olderRace)
    }

    @Test func aMarkIsAppliedByTheRunsIdentityAndSurvivesDeduplication() throws {
        let watch = run(daysAgo: 5, meters: 3_000, seconds: 720)
        var health = watch
        health.source = .appleHealth
        let marked = [health, watch].map { $0.applying([RunMark(health)]) }
        #expect(marked.map { $0.isTimeTrial } == [true, nil])
        #expect(RunDeduplication.removingDuplicates(marked).map { $0.isTimeTrial } == [true])
        #expect(try #require(estimate(marked)).isTimeTrial)
    }

    @Test func onlyRunsOfAboutTwelveMinutesCanBeMarked() {
        let twelve = run(daysAgo: 5, meters: 3_000, seconds: 720)
        let long = run(daysAgo: 4, meters: 9_000, seconds: 3_000)
        let downhill = run(daysAgo: 3, meters: 3_000, seconds: 720, loss: 150)
        let old = run(daysAgo: 90, meters: 3_000, seconds: 720)
        let candidates = RunningIntensity.timeTrialCandidates(
            runs: [old, downhill, long, twelve], today: today, calendar: calendar
        )
        #expect(candidates == [twelve])
    }

    @Test func aGoalFarBeyondCurrentFitnessIsSaid() throws {
        let found = try #require(estimate([run(daysAgo: 7, kind: .race)]))
        let realism = { (seconds: Int, weeks: Int) in
            RunningIntensity.realism(
                goal: RunningGoal(distanceMeters: 5_000, targetSeconds: seconds), estimate: found,
                targetDate: today.adding(days: weeks * 7, calendar: calendar), today: today, calendar: calendar
            )
        }
        #expect(realism(1_100, 8) == .farBeyond)
        #expect(realism(1_470, 12) == .plausible)
        #expect(realism(1_440, 10) == .ambitious)
        #expect(realism(1_440, 20) == .plausible)
        #expect(realism(1_300, 30) == .farBeyond)
        #expect(realism(1_510, 12) == .withinCurrent)
    }

    @Test func aPlanWithTooMuchIntensityIsFlagged() {
        let found = findings([planned(0, .intervals), planned(2, .tempo), planned(4, .threshold), planned(5)])
        #expect(found.contains(.manyHardSessions(week: today, count: 3)))
        #expect(found.contains(.hardShare(week: today, fraction: 0.75)))
    }

    @Test func longRunLimitsFollowTheNumberOfRuns() {
        let threeRuns = [planned(0), planned(2), planned(4, .long, minutes: 60)]
        let fourRuns = [planned(0, minutes: 30), planned(2, minutes: 30), planned(3, minutes: 30),
                        planned(4, .long, minutes: 70)]
        let lengthy = [planned(0), planned(2), planned(3), planned(4, .long, minutes: 160), planned(5, minutes: 120)]
        #expect(findings(threeRuns).isEmpty)
        #expect(findings(fourRuns).contains(.longRunShare(week: today, fraction: 70.0 / 160)))
        #expect(findings(lengthy).contains(.longRunLength(week: today, minutes: 160)))
    }

    @Test func aPlanWithoutTaperIsFlaggedAndATaperedOnePasses() {
        let race = today.adding(days: 28, calendar: calendar)
        let build = [7, 9, 11, 14, 16, 18].map { planned($0) }
        let flat = build + [21, 23, 25].map { planned($0) } + [planned(28, .race)]
        let tapered = build + [planned(22, minutes: 20), planned(25, minutes: 20), planned(28, .race)]
        #expect(findings(flat).contains(.missingTaper(race: race)))
        #expect(!findings(tapered).contains(.missingTaper(race: race)))
    }

    @Test func theTaperIsStillCheckedInTheLastWeeksFromRecordedRuns() {
        let race = today.adding(days: 7, calendar: calendar)
        let recorded = [2, 5, 9, 12].map { run(daysAgo: $0, seconds: 1_800) }
        let schedule = [planned(1), planned(3), planned(7, .race)]
        let found = RunningPlanReview.findings(
            schedule: schedule, targetDate: nil, today: today, calendar: calendar, runs: recorded
        )
        #expect(found.contains(.missingTaper(race: race)))
        #expect(!findings(schedule).contains(.missingTaper(race: race)))
    }

    @Test func missingDurationsAreReportedNotReadAsFine() {
        #expect(findings([planned(1, minutes: nil)]) == [.missingDurations(week: today)])
    }

    @Test func firstPlannedWeekUsesTheSevenDaysBeforeToday() {
        let prior = run(daysAgo: 7, seconds: 2_400)
        var duplicate = prior
        duplicate.source = .appleHealth
        let recorded = [prior, duplicate, run(daysAgo: 8), run(daysAgo: 0)]
        let schedule = [planned(1), planned(3), planned(8, minutes: 90)]
        let found = RunningPlanReview.findings(
            schedule: schedule, targetDate: nil, today: today, calendar: calendar, runs: recorded
        )
        #expect(found == [.weeklyIncrease(week: today, fraction: 0.5),
                          .weeklyIncrease(week: today.adding(days: 7, calendar: calendar), fraction: 0.5)])
    }

    @Test func incompleteHistorySuppressesTheFirstWeekComparison() {
        let schedule = [planned(1, minutes: 60)]
        let prior = run(daysAgo: 3, seconds: 1_800)
        let invalid = run(daysAgo: 5, seconds: 0)
        #expect(RunningPlanReview.findings(
            schedule: schedule, targetDate: nil, today: today, calendar: calendar, runs: [prior, invalid]
        ).isEmpty)
        #expect(RunningPlanReview.findings(
            schedule: schedule, targetDate: nil, today: today, calendar: calendar, runs: [prior],
            historyComplete: false
        ).isEmpty)
        #expect(findings(schedule).isEmpty)
    }

    @Test func aGapOrRaceWeekDoesNotUseTheRecordedBaseline() {
        let prior = run(daysAgo: 3, seconds: 1_800)
        for schedule in [[planned(8, minutes: 60)], [planned(1, .race, minutes: 60)]] {
            let found = RunningPlanReview.findings(
                schedule: schedule, targetDate: nil, today: today, calendar: calendar, runs: [prior]
            )
            #expect(found.isEmpty)
        }
    }
}
