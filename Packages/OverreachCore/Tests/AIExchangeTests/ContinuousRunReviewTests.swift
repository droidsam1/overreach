@testable import AIExchange
import Analytics
import Domain
import Foundation
import Testing

struct ContinuousRunReviewTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2027, month: 1, day: 4)

    private func review(
        distance: Int, known: Bool = true, repetitions: Int? = nil, total: Double = 1_000,
        purpose: PlannedRun.Purpose = .easy, warmUp: Int? = nil, coolDown: Int? = nil,
        hasGoal: Bool = true, painful: Bool = false, segments: Int = 1, daysAgo: Int = 3, extraPainful: Bool = false
    ) -> [PlanEvaluation.Diagnostic] {
        let start = today.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
        let splits = RunWalkSplits.Part(distanceMeters: 1_000, durationSeconds: 400, segments: segments,
                                       longestSegmentMeters: segments == 1 ? 1_000 : nil)
        let run = RunActivity(id: "run", source: .garmin, startedAt: start, durationSeconds: 400,
                              distanceMeters: total, runWalk: known ? .init(running: splits) : nil)
        let prescription = PlannedRun.Prescription(
            repetitions: repetitions, recoverySeconds: nil, intensityBasis: nil, intensityTarget: nil,
            structure: .init(warmUpMinutes: warmUp, coolDownMinutes: coolDown)
        )
        let planned = PlannedRun(day: today, purpose: purpose, distanceMeters: distance, prescription: prescription)
        let running = hasGoal ? RunningGoal(distanceMeters: 1_000_000, aimsForPainFree: true) : nil
        var goal = TrainingGoal(kind: .hybrid, running: running)
        if painful {
            var report = RunPainReport(run)
            report.answer(during: 8, after: 8, settledByMorning: false)
            goal.record(report)
        }
        var runs = [run]
        if extraPainful {
            let recent = RunActivity(
                id: "painful", source: .garmin,
                startedAt: today.adding(days: -1, calendar: calendar).startDate(in: calendar),
                durationSeconds: 4_000, distanceMeters: 10_000,
                runWalk: .init(running: .init(distanceMeters: 10_000, durationSeconds: 4_000,
                                             segments: 1, longestSegmentMeters: 10_000))
            )
            var report = RunPainReport(recent)
            report.answer(during: 8, after: 8, settledByMorning: false)
            goal.record(report)
            runs.append(recent)
        }
        goal.setRunningSchedule([planned])
        let snapshot = PlanEvaluationSnapshot(today: today, calendar: calendar, exercises: [],
                                              profile: AthleteProfile(goal: goal), runs: runs)
        return PlanProjection(snapshot, history: PlanEvaluationHistory(snapshot)).continuousRunReview
    }

    @Test(arguments: [999, 1_250])
    func atOrBelowTheStepPasses(_ distance: Int) {
        #expect(review(distance: distance).isEmpty)
    }

    @Test func aboveTheStepWarns() {
        let warnings = review(distance: 1_251)
        #expect(warnings.first?.code == "continuousRunIncrease")
        #expect(warnings.first?.evidence?.key == "continuous-run-plan-step")
    }

    @Test func appCanRemoveTheLastWalkBreak() {
        #expect(review(distance: 1_400, total: 1_300).isEmpty)
        #expect(review(distance: 1_401, total: 1_300).first?.code == "continuousRunIncrease")
    }

    @Test func missingContinuityIsUnavailableAndIntervalsAreSkipped() {
        #expect(review(distance: 2_000, known: false).first?.code == "continuousRunUnavailable")
        #expect(review(distance: 2_000, repetitions: 4).isEmpty)
    }

    @Test func ambiguousIntervalsAndSessionTotalsAreSkipped() {
        #expect(review(distance: 2_000, purpose: .intervals).isEmpty)
        #expect(review(distance: 2_000, warmUp: 10).isEmpty)
        #expect(review(distance: 2_000, coolDown: 5).isEmpty)
    }

    @Test func progressionRequiresGoalAndAccountsForStandalonePain() {
        #expect(review(distance: 1_400, total: 1_300, painful: true).first?.code == "continuousRunUnavailable")
        #expect(review(distance: 1_400, total: 1_300, hasGoal: false).first?.code == "continuousRunIncrease")
    }

    @Test func aggregateDistanceCannotProveContinuousStretch() {
        #expect(review(distance: 3_000, segments: 4).first?.code == "continuousRunUnavailable")
    }

    @Test func aLongGapDoesNotAllowAnotherStep() {
        #expect(review(distance: 1_250, daysAgo: 20).first?.code == "continuousRunIncrease")
    }

    @Test func painfulLongRunsDoNotRaiseTheBaseline() {
        #expect(review(distance: 5_000, extraPainful: true).first?.code == "continuousRunIncrease")
        #expect(review(distance: 1_250, daysAgo: 14).isEmpty)
    }
}
