import Analytics
import Domain
import Foundation
import Testing

/// What the app does with a hybrid plan's intent: places undated runs, applies a week's adjustment, follows the
/// weekly range and rest blocks, and counts only required sessions as missed (ADR-0054).
@Suite("Hybrid planning")
struct HybridPlanningTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()
    private let start = CalendarDay(year: 2027, month: 1, day: 4)  // a Monday
    private let upper = Routine(name: "Upper")
    private let lower = Routine(name: "Lower")

    private func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar) }
    private var week: [CalendarDay] { (0..<7).map(day) }

    private func session(_ routine: Routine, on offset: Int) -> StrengthSession {
        let begin = day(offset).startDate(in: calendar).addingTimeInterval(18 * 3_600)
        return StrengthSession(name: routine.name, startedAt: begin, endedAt: begin.addingTimeInterval(3_600),
                               routineID: routine.id)
    }

    private func block(
        perWeek: Int? = 3, minimum: Int? = nil, maximum: Int? = nil, weeks: Int = 4,
        adjustments: [TrainingBlock.WeekAdjustment] = []
    ) -> TrainingBlock {
        TrainingBlock(focus: .strength, start: start, plannedWeeks: weeks, isDeclared: true, name: "Base",
                      routineIDs: [upper.id, lower.id], sessionsPerWeek: perWeek, minSessionsPerWeek: minimum,
                      maxSessionsPerWeek: maximum, weekAdjustments: adjustments)
    }

    // MARK: Placing run sessions

    @Test func preferredDaysComeFirstAndRunsSpreadOut() {
        let tuesday = 3, saturday = 7
        let days = RunSessionPlacement.days(
            for: [.init(preferredWeekdays: [saturday, tuesday]), .init(preferredWeekdays: [saturday, tuesday]),
                  .init()],
            week: week, busy: [], lowerBody: [], earliest: start, calendar: calendar
        )
        // Saturday, then Tuesday; the third run avoids the days next to them.
        #expect(days == [day(5), day(1), day(3)])
    }

    @Test func busyDaysAndTheDayAfterLowerBodyAreNeverUsed() {
        let days = RunSessionPlacement.days(
            for: [.init(preferredWeekdays: [3], avoidsDayAfterLowerBody: true)], week: week, busy: [day(3)],
            lowerBody: [day(0)], earliest: day(2), calendar: calendar
        )
        #expect(days.first.flatMap { $0 } == day(5))
        let full = RunSessionPlacement.days(
            for: [.init(), .init()], week: Array(week.prefix(2)), busy: [day(0)], lowerBody: [], earliest: start,
            calendar: calendar
        )
        #expect(full == [day(1), nil])
    }

    @Test func theSameInputsGiveTheSameDays() {
        let requests: [RunSessionPlacement.Request] = [.init(preferredWeekdays: [4]), .init(), .init()]
        let first = RunSessionPlacement.days(for: requests, week: week, busy: [day(6)], lowerBody: [],
                                             earliest: start, calendar: calendar)
        let second = RunSessionPlacement.days(for: requests, week: week, busy: [day(6)], lowerBody: [],
                                              earliest: start, calendar: calendar)
        #expect(first == second)
        #expect(Set(first.compactMap { $0 }).count == 3)
    }

    // MARK: Week adjustments

    @Test func aWeekAdjustmentScalesSetsAndShiftsEffortAndRescalesLoads() throws {
        let lighter = TrainingBlock.WeekAdjustment(week: 4, setsMultiplier: 0.6, rpeOffset: -1)
        let plan = block(adjustments: [lighter])
        #expect(PlanWeekAdjustment.current(blocks: [plan], today: day(14), calendar: calendar) == nil)
        let current = try #require(PlanWeekAdjustment.current(blocks: [plan], today: day(22), calendar: calendar))
        #expect(current.week == 4)

        let target = ExerciseTarget(
            sets: Array(repeating: PlannedSet(weightKg: 100, reps: 5, targetRPE: 8), count: 5), reasons: []
        )
        let adjusted = PlanWeekAdjustment.applied(current.adjustment, week: 4, to: target, incrementKg: 2.5)
        #expect(adjusted.sets == Array(repeating: PlannedSet(weightKg: 97.5, reps: 5, targetRPE: 7), count: 3))
        #expect(adjusted.reasons.first == .plannedWeek(week: 4, sets: 3, rpeOffset: -1))

        let harder = TrainingBlock.WeekAdjustment(week: 2, setsMultiplier: 1.5, rpeOffset: 3)
        let more = PlanWeekAdjustment.applied(harder, week: 2, to: target)
        #expect(more.sets.count == 8)
        #expect(more.sets.allSatisfy { $0.targetRPE == 10 })
    }

    @Test func aPlannedEffortOffsetChangesTheLoadsAndOnlyThat() {
        let target = ExerciseTarget(
            sets: [PlannedSet(weightKg: 100, reps: 5, targetRPE: 8), PlannedSet(weightKg: nil, reps: 8, targetRPE: 8),
                   PlannedSet(weightKg: 0, reps: 8, targetRPE: 8)],
            reasons: []
        )
        let easier = PlanWeekAdjustment.applied(
            .init(week: 3, rpeOffset: -1), week: 3, to: target, incrementKg: 2.5
        )
        #expect(easier.sets.map(\.weightKg) == [97.5, nil, 0])
        #expect(easier.sets.allSatisfy { $0.targetRPE == 7 })
        let harder = PlanWeekAdjustment.applied(.init(week: 3, rpeOffset: 1), week: 3, to: target, incrementKg: 2.5)
        #expect(harder.sets.first?.weightKg == 102.5)
        // With a coarse step the load never moves the wrong way.
        let coarse = PlanWeekAdjustment.applied(.init(week: 3, rpeOffset: -1), week: 3, to: target, incrementKg: 10)
        #expect(coarse.sets.first?.weightKg == 100)
        let raised = PlanWeekAdjustment.applied(.init(week: 3, rpeOffset: 1), week: 3, to: target, incrementKg: 10)
        #expect(raised.sets.first?.weightKg == 100)
        let fewer = PlanWeekAdjustment.applied(
            .init(week: 3, setsMultiplier: 0.5), week: 3, to: target, incrementKg: 2.5
        )
        #expect(fewer.sets.map(\.weightKg) == [100, nil])
    }

    @Test func assistanceStaysInAPlannedWeekAndADeload() {
        let target = ExerciseTarget(
            sets: Array(repeating: PlannedSet(weightKg: 30, reps: 5, targetRPE: 8), count: 4), reasons: []
        )
        for offset in [-1.0, 1.0] {
            let week = PlanWeekAdjustment.applied(
                .init(week: 3, rpeOffset: offset), week: 3, to: target, loadIsAssistance: true
            )
            #expect(week.sets.map(\.weightKg) == [30, 30, 30, 30])
            #expect(week.sets.allSatisfy { $0.targetRPE == 8 + offset })
        }
        let deload = DeloadPlan.standard.applied(to: target, incrementKg: 2.5, loadIsAssistance: true)
        #expect(deload.sets == Array(repeating: PlannedSet(weightKg: 30, reps: 5, targetRPE: 7), count: 2))
        #expect(deload.reasons.first == .deloadWeek(sets: 2, loadReduction: 0, maximumRPE: 7))
    }

    // MARK: Frequency range and rest blocks

    @Test func aBlockWithoutStrengthOffersNoSession() {
        let rest = block(perWeek: 0)
        #expect(rest.isStrengthRest)
        #expect(PlanSchedule.next(blocks: [rest], routines: [upper, lower], sessions: [], today: day(1),
                                  calendar: calendar) == nil)
    }

    @Test func theWeeklyMaximumStopsFurtherSessionsUntilNextWeek() {
        let plan = block(perWeek: 2, maximum: 2)
        let done = [session(upper, on: 0), session(lower, on: 1)]
        #expect(PlanSchedule.next(blocks: [plan], routines: [upper, lower], sessions: done, today: day(2),
                                  calendar: calendar) == nil)
        #expect(PlanSchedule.next(blocks: [plan], routines: [upper, lower], sessions: done, today: day(7),
                                  calendar: calendar)?.routine == upper)
        let open = block(perWeek: 2)
        #expect(PlanSchedule.next(blocks: [open], routines: [upper, lower], sessions: done, today: day(2),
                                  calendar: calendar) != nil)
    }

    @Test func onlyTheMinimumCountsAsMissed() throws {
        let plan = block(perWeek: 3, minimum: 2)
        #expect(plan.requiredSessionsPerWeek == 2)
        // Two sessions in each of the first two weeks: the minimum, so no adjustment.
        let sessions = [0, 2, 7, 9].map { session(upper, on: $0) }
        let review = try #require(PlanReviewer.review(blocks: [plan], sessions: sessions, today: day(15),
                                                      calendar: calendar))
        #expect(review.weeks.map(\.planned) == [2, 2, 2])
        #expect(review.adjustments.isEmpty)
    }

    @Test func aRestBlockIsNeverBehind() throws {
        let rest = block(perWeek: 0)
        let review = try #require(PlanReviewer.review(blocks: [rest], sessions: [], today: day(15),
                                                      calendar: calendar))
        #expect(review.weeks.allSatisfy { $0.planned == 0 })
        #expect(review.adjustments.isEmpty)
    }

    // MARK: Holds

    @Test func aRoutineHoldStartsTheFirstSessionThenProgressionTakesOver() {
        let plank = UUID()
        let hold = RoutineHold(exerciseID: plank, sets: 2, seconds: 40)
        #expect(PerformanceProgression.holds(previous: [], start: hold) == [40, 40])
        #expect(PerformanceProgression.holds(previous: []) == [20, 20, 20])
        let logged = [WorkoutSet(weightKg: nil, reps: nil, durationSeconds: 30)]
        #expect(PerformanceProgression.holds(previous: logged, mayProgress: false, start: hold) == [30])
    }
}
