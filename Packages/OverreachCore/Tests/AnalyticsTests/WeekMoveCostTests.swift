import Domain
import Foundation
import Testing
@testable import Analytics

@Suite("Weekly move costs")
struct WeekMoveCostTests {
    private let today = CalendarDay(year: 2026, month: 12, day: 9)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }

    @Test func priorityChangesWhichWorkIsProtected() throws {
        let run = PlannedRun(day: day(-1), purpose: .intervals, durationMinutes: 45)
        let easy = PlannedRun(day: day(1), purpose: .easy, durationMinutes: 30)
        let race = PlannedRun(day: day(5), purpose: .race, durationMinutes: 50)
        func plan(_ priority: DisciplinePriority) -> WeekReplanner.Proposal? {
            var goal = TrainingGoal(kind: .hybrid, priority: priority)
            goal.setRunningSchedule([run, easy, race])
            return WeekReplanner.assessment(.init(goal: goal), today: today, calendar: calendar)
        }
        let running = try #require(plan(.running))
        let cost = try #require(running.moveCosts.first)
        #expect(cost.priority == .key)
        #expect(cost.target == day(2))
        #expect(cost.displaced.isEmpty)
        #expect(running.runs.first { $0.id == race.id } == race)
        let strength = plan(.strength)
        #expect(strength == nil)
    }

    @Test func requiredMinutesRemainVisible() throws {
        let key = PlannedRun(day: day(-1), purpose: .tempo, durationMinutes: 45)
        let easy = PlannedRun(day: day(0), purpose: .easy, durationMinutes: 32)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([key, easy])
        let inputs = WeekReplanner.Inputs(goal: goal)
        let plan = WeekReplanPlan(goal: goal, inputs: inputs, today: today, calendar: calendar, settings: .init())
        let cost = plan.moveCost(id: key.id, target: today, priority: .key, kind: .run(hard: true))
        #expect(cost.displaced == [.init(id: easy.id, minutes: 32, priority: .supporting)])
    }

    @Test func noSafeSlotLeavesMissedWorkUnmadeAndRaceUntouched() throws {
        let key = PlannedRun(day: day(-1), purpose: .long, durationMinutes: 90)
        let race = PlannedRun(day: day(3), purpose: .race, durationMinutes: 50)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([key, race])
        let result = try #require(WeekReplanner.assessment(
            .init(goal: goal), today: today, calendar: calendar
        ))
        #expect(result.moveCosts.isEmpty)
        #expect(result.runs == [key, race])
        #expect(!result.notMadeUp.isEmpty)
    }

    @Test func unknownRequiredMinutesAreNotFree() throws {
        let key = PlannedRun(day: day(-1), purpose: .tempo, durationMinutes: 45)
        let unknown = PlannedRun(day: day(1), purpose: .easy, distanceMeters: 5000)
        let known = PlannedRun(day: day(2), purpose: .easy, durationMinutes: 30)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([key, unknown, known])
        let result = try #require(WeekReplanner.assessment(
            .init(goal: goal, unavailableDays: Set((3...6).map(day))), today: today, calendar: calendar
        ))
        #expect(result.moveCosts.first?.target == day(2))
        #expect(result.moveCosts.first?.displaced.first?.minutes == 30)
        #expect(result.runs.first { $0.id == unknown.id }?.isPostponed == false)
    }

    @Test func recordedRunDaysCannotHideDisplacedWork() throws {
        let key = PlannedRun(day: day(-2), purpose: .tempo, durationMinutes: 45)
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        let recorded = RunActivity(id: "recorded", source: .garmin, startedAt: today.startDate(in: calendar),
                                   durationSeconds: 1800, distanceMeters: 5000)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([key, easy])
        let result = try #require(WeekReplanner.assessment(
            .init(goal: goal, recordedRuns: [recorded]), today: today, calendar: calendar
        ))
        #expect(result.moveCosts.first?.target == day(1))
        #expect(result.runs.first { $0.id == easy.id }?.isPostponed == false)
    }

    @Test func nextKeyLegSessionMakesAnAdjacentSlotMoreCostly() throws {
        let legs = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Legs", exerciseIDs: [legs.id])
        let key = PlannedRun(day: day(-1), purpose: .tempo, durationMinutes: 45)
        var goal = TrainingGoal(kind: .hybrid, priority: .balanced)
        goal.setRunningSchedule([key])
        goal.setStrengthSchedule([PlannedStrength(day: day(2), routineID: routine.id)])
        let result = try #require(WeekReplanner.assessment(
            .init(goal: goal, unavailableDays: [day(5), day(6)], routines: [routine], exercises: [legs]),
            today: today, calendar: calendar
        ))
        #expect(result.moveCosts.first?.target == day(4))
        #expect(result.moveCosts.first?.nextKeyAdjacent == false)
    }

    @Test func matchedHistoryOnlyDescribesFeasibleTies() throws {
        let upper = Exercise(name: "Press", primaryMuscles: [.chest])
        let routine = Routine(name: "Upper", exerciseIDs: [upper.id])
        let key = PlannedRun(day: day(-1), purpose: .tempo, durationMinutes: 45)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([key])
        goal.setStrengthSchedule([PlannedStrength(day: day(1), routineID: routine.id),
                                  PlannedStrength(day: day(2), routineID: routine.id)])
        let group = RunLiftPairingComparison.Group(
            kind: .init(order: .runThenLift, legDemand: .none, runType: .hard, outcome: .lift(exercise: upper.id)),
            interval: .underThreeHours, sameDay: true
        )
        let spread = LiftingReadinessComparison.Spread(count: 0, median: nil, range: nil)
        func result(_ pairs: Int) -> RunLiftPairingComparison.GroupResult {
            .init(group: group, pairs: pairs, unmatched: 0, differences: spread, effortDifferences: spread,
                  symptomatic: [], excluded: [:], shortOfPrescription: 0, isContradicted: false,
                  pattern: .insufficient)
        }
        let inputs = WeekReplanner.Inputs(
            goal: goal, unavailableDays: Set((3...6).map(day)), routines: [routine], exercises: [upper],
            pairingHistory: [result(0), result(3)]
        )
        let proposal = try #require(WeekReplanner.assessment(inputs, today: today, calendar: calendar))
        #expect(proposal.moveCosts.first?.target == day(1))
        #expect(proposal.pairingContexts.map(\.target) == [day(1), day(2)])
        #expect(proposal.pairingContexts.allSatisfy { $0.pairs == 3 })
        var constrained = inputs
        constrained.unavailableDays.insert(day(2))
        let single = WeekReplanner.assessment(constrained, today: today, calendar: calendar)
        #expect(single?.pairingContexts.isEmpty == true)
    }

    @Test func twoAdjacentKeyDaysCostMoreThanOne() throws {
        let legs = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Legs", exerciseIDs: [legs.id])
        let missed = PlannedStrength(day: day(-2), routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid, priority: .balanced)
        goal.setStrengthSchedule([missed, PlannedStrength(day: day(1), routineID: routine.id),
                                  PlannedStrength(day: day(3), routineID: routine.id)])
        let inputs = WeekReplanner.Inputs(goal: goal, unavailableDays: [today], routines: [routine], exercises: [legs])
        let result = try #require(WeekReplanner.assessment(inputs, today: today, calendar: calendar))
        #expect(result.moveCosts.first?.target == day(4))
        #expect(result.moveCosts.first?.previousKeyAdjacent == true)
        #expect(result.moveCosts.first?.nextKeyAdjacent == false)
    }
}
