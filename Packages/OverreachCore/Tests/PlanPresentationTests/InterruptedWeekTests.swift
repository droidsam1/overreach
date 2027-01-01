import Analytics
import Domain
import Fixtures
import Foundation
import PresentationKit
@testable import PlanPresentation
import Testing

@Suite("Interrupted week explanations")
struct InterruptedWeekTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2027, month: 1, day: 4)

    private func block() -> TrainingBlock {
        TrainingBlock(focus: .strength, start: start, plannedWeeks: 5, isDeclared: true,
                      sessionsPerWeek: 3, minSessionsPerWeek: 2)
    }

    private func weeks(_ block: TrainingBlock, days: [Int]) -> [PlanWeek] {
        let sessions = days.map {
            let date = start.adding(days: $0, calendar: calendar).startDate(in: calendar)
            return StrengthSession(name: "Session", startedAt: date, endedAt: date.addingTimeInterval(3600))
        }
        return PlanReviewer.review(blocks: [block], sessions: sessions,
                                   today: start.adding(days: 9, calendar: calendar), calendar: calendar)?.weeks ?? []
    }

    @Test func distinguishesReductionIllnessAndMissedWork() {
        var plan = block()
        let missed = weeks(plan, days: [0])
        let explanation = InterruptedWeekExplanation.make(
            block: plan, weeks: missed, historyAvailable: true, checkIns: []
        )
        #expect(explanation?.context == .missedRequired)
        #expect(explanation?.summary.contains("1") == true)
        let sick = CheckIn(day: start.adding(days: 2, calendar: calendar), isSick: true)
        #expect(InterruptedWeekExplanation.make(block: plan, weeks: missed, historyAvailable: true,
                                                checkIns: [sick])?.context == .illness)
        let warning = CheckIn(day: start.adding(days: 3, calendar: calendar), isSick: true,
                              exerciseWarningSigns: true)
        let flagged = InterruptedWeekExplanation.make(
            block: plan, weeks: missed, historyAvailable: true, checkIns: [warning]
        )
        #expect(flagged?.context == .warningSigns)
        #expect(flagged?.urgency == HealthAdviceText.exerciseWarningUrgency)
        #expect(flagged?.nextAction == HealthAdviceText.exerciseWarningAdvice)
        plan.weekAdjustments = [.init(week: 1, setsMultiplier: 0.6)]
        #expect(InterruptedWeekExplanation.make(block: plan, weeks: missed, historyAvailable: true,
                                                checkIns: [])?.context == .plannedReduction)
        let intent = StrengthMaintenanceIntent(
            start: start, end: start.adding(days: 6, calendar: calendar),
            review: start.adding(days: 4, calendar: calendar),
            priority: .busySchedule, exerciseIDs: [UUID()], muscleGroups: [],
            doses: []
        )
        var valid = intent
        let exercise = UUID()
        valid.exerciseIDs = [exercise]
        valid.doses = [.init(routineID: UUID(), exerciseID: exercise, originalSets: 3, sets: 2)]
        #expect(InterruptedWeekExplanation.make(block: plan, weeks: missed, historyAvailable: true,
                                                checkIns: [], maintenance: valid)?.context == .maintenance)
    }

    @Test func optionalAndResolvedWeeksAndUnavailableHistoryStayQuiet() {
        var plan = block()
        let optional = Routine(name: "Optional")
        plan.optionalRoutineIDs = [optional.id]
        let required = StrengthSession(name: "Required", startedAt: start.startDate(in: calendar),
                                       endedAt: start.startDate(in: calendar).addingTimeInterval(3600))
        let extra = StrengthSession(name: "Optional", startedAt: start.startDate(in: calendar),
                                    endedAt: start.startDate(in: calendar).addingTimeInterval(3600),
                                    routineID: optional.id)
        let review = PlanReviewer.review(
            blocks: [plan], sessions: [required, extra],
            today: start.adding(days: 9, calendar: calendar), calendar: calendar
        )
        #expect(review?.weeks.first?.done == 1)
        let missed = weeks(plan, days: [0])
        let unavailablefalse = InterruptedWeekExplanation.make(
            block: plan, weeks: missed, historyAvailable: false, checkIns: []
        )
        #expect(unavailablefalse == nil)
        let unavailabletrue = InterruptedWeekExplanation.make(
            block: plan, weeks: missed, historyAvailable: true, checkIns: nil
        )
        #expect(unavailabletrue == nil)
        #expect(InterruptedWeekExplanation.make(block: plan, weeks: weeks(plan, days: [0, 1]),
                                                historyAvailable: true, checkIns: []) == nil)
        #expect(InterruptedWeekExplanation.make(block: plan, weeks: weeks(plan, days: [0, 7, 8]),
                                                historyAvailable: true, checkIns: []) == nil)
    }

    @MainActor @Test func dismissalLeavesPlanUnchanged() {
        let plan = block()
        let progress = [(block: plan, weeks: weeks(plan, days: [0]))]
        let row = ImportedPlanProgressRow.availableRows(progress, in: calendar, checkIns: [])[0]
        let store = TestStore()
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store)
        let key = "plan.interruption.\(start.year)-\(start.month)-\(start.day).1"
        let previous = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(previous, forKey: key) }
        UserDefaults.standard.removeObject(forKey: key)
        #expect(model.visibleInterruption(for: row) != nil)
        model.dismissInterruption(block: start, week: 1)
        #expect(model.visibleInterruption(for: row) == nil)
        #expect(progress[0].block == plan)
    }
}
