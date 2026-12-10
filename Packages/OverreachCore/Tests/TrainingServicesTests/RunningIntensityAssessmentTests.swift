import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Running intensity assessment")
struct RunningIntensityAssessmentTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 20)

    private func run(daysAgo: Int, seconds: Double, kind: RunActivity.Kind? = nil) -> RunActivity {
        let start = today.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
        return RunActivity(id: "\(daysAgo)", source: .garmin, startedAt: start, durationSeconds: seconds,
                           distanceMeters: 5_000, kind: kind)
    }

    private func goal(targetSeconds: Int?, easy: [RunActivity]) -> TrainingGoal {
        var goal = TrainingGoal(kind: .hybrid)
        goal.running = RunningGoal(distanceMeters: 5_000, targetSeconds: targetSeconds)
        goal.setRunningSchedule(easy.map {
            PlannedRun(day: CalendarDay($0.startedAt, calendar: calendar), purpose: .easy,
                       completion: PlannedRunCompletion($0))
        })
        return goal
    }

    @Test func easyRunsRunTooFastAreNoticed() {
        let easy = [2, 4, 6, 8].map { run(daysAgo: $0, seconds: 1_600) }
        let assessment = RunningIntensityAssessment.assess(
            goal: goal(targetSeconds: 1_440, easy: easy), runs: easy + [run(daysAgo: 20, seconds: 1_500, kind: .race)],
            today: today, calendar: calendar
        )
        #expect(assessment.easyRunsTooFast)
        #expect(assessment.targets.map(\.zone) == [.easy, .threshold, .interval, .goal])
    }

    private func paceAssessment(
        _ paces: [Double], linked: Bool = true, purpose: PlannedRun.Purpose = .threshold, hasWorkPace: Bool = false
    ) -> RunningIntensityAssessment {
        let runs = paces.enumerated().map { index, pace in
            var activity = run(daysAgo: index + 1, seconds: (hasWorkPace ? 400 : pace) * 5)
            activity.workPaceSecondsPerKm = hasWorkPace ? pace : nil
            return activity
        }
        var goal = goal(targetSeconds: 1_440, easy: [])
        goal.setRunningSchedule(runs.reversed().map {
            PlannedRun(day: CalendarDay($0.startedAt, calendar: calendar), purpose: purpose,
                       completion: linked ? PlannedRunCompletion($0) : nil,
                       prescription: .init(intensityBasis: .pace, intensityTarget: 300))
        })
        return RunningIntensityAssessment.assess(goal: goal, runs: runs, today: today, calendar: calendar)
    }

    @Test func threeSlowRunsOutOfFourTriggerTheSuggestion() {
        #expect(paceAssessment([320, 316, 330, 300]).hardRunsTooSlow)
        #expect(!paceAssessment([300, 316, 320, 315, 330]).hardRunsTooSlow)
        #expect(!paceAssessment([320, 316, 330]).hardRunsTooSlow)
    }

    @Test func oneSlowRunOrNoLinksDoesNotTriggerTheSuggestion() {
        #expect(!paceAssessment([320, 300, 300, 300]).hardRunsTooSlow)
        #expect(!paceAssessment([320, 320, 320, 320], linked: false).hardRunsTooSlow)
    }

    @Test func intervalPaceExcludesRecovery() {
        #expect(paceAssessment([320, 316, 330, 300], purpose: .intervals, hasWorkPace: true).hardRunsTooSlow)
        #expect(!paceAssessment([300, 300, 300, 300], purpose: .intervals, hasWorkPace: true).hardRunsTooSlow)
        #expect(!paceAssessment([400, 400, 400, 400], purpose: .intervals).hardRunsTooSlow)
    }

    private func effort(daysAgo: Int, seconds: Int, speed: Double) -> (RunActivity, RunningTrack) {
        let start = today.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
        let run = RunActivity(id: "effort-\(daysAgo)", source: .garmin, startedAt: start,
                              durationSeconds: Double(seconds), distanceMeters: Double(seconds) * speed)
        let samples = stride(from: 0, through: seconds, by: 5).map { seconds in
            RunningTrack.Sample(date: start.addingTimeInterval(Double(seconds)),
                                distanceMeters: Double(seconds) * speed)
        }
        return (run, RunningTrack(samples: samples))
    }

    private func assess(
        _ efforts: [(RunActivity, RunningTrack)], targetSeconds: Int, easy: [RunActivity] = [],
        extra: [RunActivity] = []
    ) -> RunningIntensityAssessment {
        RunningIntensityAssessment.assess(
            goal: goal(targetSeconds: targetSeconds, easy: easy), runs: efforts.map { $0.0 } + extra,
            today: today, calendar: calendar, tracks: Dictionary(uniqueKeysWithValues: efforts.map { ($0.0.id, $0.1) })
        )
    }

    @Test func steadyEasyRunsGiveNoEstimate() {
        let easy = [effort(daysAgo: 2, seconds: 1_800, speed: 2.5), effort(daysAgo: 5, seconds: 1_800, speed: 2.5)]
        #expect(assess(easy, targetSeconds: 1_500).estimate == nil)
    }

    @Test func linkedEasyRunsDoNotCountEvenWithAPaceDifference() {
        let easy = [effort(daysAgo: 2, seconds: 180, speed: 3.5), effort(daysAgo: 5, seconds: 720, speed: 3)]
        #expect(assess(easy, targetSeconds: 1_500, easy: easy.map { $0.0 }).estimate == nil)
    }

    @Test func twoHardEffortsGiveAOneSidedTrainingEstimate() throws {
        let efforts = [effort(daysAgo: 2, seconds: 180, speed: 4.5), effort(daysAgo: 5, seconds: 720, speed: 4)]
        let result = assess(efforts, targetSeconds: 1_500)
        let estimate = try #require(result.estimate)
        #expect(estimate.source == .training)
        #expect(estimate.seconds == 1_800)
        #expect(abs(estimate.distanceMeters - 6_965.217) < 0.01)
        let range = try #require(estimate.trainingPaceRangeSecondsPerKm)
        #expect(abs(range.lowerBound - estimate.seconds / estimate.distanceMeters * 1_000) < 0.001)
        #expect(range.upperBound == range.lowerBound / 0.95)
        #expect(result.targets.map(\.zone) == [.easy, .threshold, .interval, .goal])
        #expect(result.realism == .withinCurrent)
        #expect(assess(efforts, targetSeconds: 900).realism == nil)
    }

    @Test(arguments: [false, true])
    func raceEquivalentAtEightyFourDaysTakesPrecedence(_ markedTrial: Bool) {
        let efforts = [effort(daysAgo: 2, seconds: 180, speed: 4.5), effort(daysAgo: 5, seconds: 720, speed: 4)]
        let source: RunningIntensity.Source = markedTrial ? .timeTrial : .race
        for age in [84, 85] {
            var performance = run(daysAgo: age, seconds: 1_800, kind: markedTrial ? .training : .race)
            performance.isTimeTrial = markedTrial
            let result = assess(efforts, targetSeconds: 900, extra: [performance])
            #expect(result.estimate?.source == (age == 85 ? .training : source))
            #expect(result.realism == (age == 85 ? nil : .farBeyond))
        }
    }

    @Test func aGoalWithoutATimeGetsNoPaces() {
        let assessment = RunningIntensityAssessment.assess(
            goal: goal(targetSeconds: nil, easy: []), runs: [run(daysAgo: 20, seconds: 1_500, kind: .race)],
            today: today, calendar: calendar
        )
        #expect(assessment.estimate == nil)
        #expect(assessment.targets.isEmpty)
    }
}
