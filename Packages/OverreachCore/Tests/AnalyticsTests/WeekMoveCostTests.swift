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
}
