import Analytics
import Domain
import Testing

@Suite("Practical cycle notes")
struct CyclePracticalNotesTests {
    private let calendar = CycleFixture.calendar

    @Test func warmerNeedsHeatAndTheLutealWindow() {
        #expect(CyclePracticalNotes.runsWarmer(heat: .warm, phase: .luteal))
        #expect(CyclePracticalNotes.runsWarmer(heat: .easeOff, phase: .lateLuteal))
        #expect(!CyclePracticalNotes.runsWarmer(heat: nil, phase: .luteal))
        #expect(!CyclePracticalNotes.runsWarmer(heat: .warm, phase: .follicular))
        #expect(!CyclePracticalNotes.runsWarmer(heat: .warm, phase: nil))
    }

    @Test func aRaceCountsUpToTheLastStartPlusThePeriodLength() {
        // No period observed to its end but the single-day ones: one day each.
        let history = CycleFixture.history([28, 28])
        let predicted = CycleFixture.day(20)...CycleFixture.day(26)
        func day(_ offset: Int) -> CalendarDay? {
            let goal = TrainingGoal(kind: .strength, targetDate: CycleFixture.day(offset))
            return CyclePracticalNotes.raceDay(
                goal: goal, predicted: predicted, history: history, calendar: calendar
            )
        }
        #expect(day(19) == nil)
        #expect(day(20) == CycleFixture.day(20))
        #expect(day(26) == CycleFixture.day(26))
        #expect(day(27) == nil)
    }

    @Test func anUnknownPeriodLengthIsFiveDaysAndPlannedRacesCount() {
        let history = CycleHistory(events: [], on: CycleFixture.today, calendar: calendar)
        let predicted = CycleFixture.day(20)...CycleFixture.day(26)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([PlannedRun(day: CycleFixture.day(30), purpose: .race)])
        let raceDay = { (goal: TrainingGoal) in
            CyclePracticalNotes.raceDay(goal: goal, predicted: predicted, history: history, calendar: calendar)
        }
        #expect(raceDay(goal) == CycleFixture.day(30))
        goal.setRunningSchedule([PlannedRun(day: CycleFixture.day(31), purpose: .race)])
        #expect(raceDay(goal) == nil)
    }

    @Test func ferritinAfterTwoHeavyDaysOfTheLatestPeriodOrARecentSign() {
        func asks(_ heavy: [Int], logs: [CycleDayLog] = [], natural: Bool = true) -> Bool {
            let events = [-31, -30, -3, -2].map {
                MenstrualEvent(day: CycleFixture.day($0), flow: heavy.contains($0) ? .heavy : .medium)
            }
            let history = CycleHistory(events: events, logs: logs, on: CycleFixture.today, calendar: calendar)
            return CyclePracticalNotes.asksFerritinCheck(
                history: history, isNaturalCycle: natural, calendar: calendar
            )
        }
        #expect(asks([-3, -2]))
        #expect(!asks([-3]))
        #expect(!asks([-31, -30]))
        #expect(!asks([-3, -2], natural: false))
        let sign = { (offset: Int) in CycleDayLog(day: CycleFixture.day(offset), bleedingSigns: [.flooding]) }
        #expect(asks([], logs: [sign(-89)], natural: false))
        #expect(!asks([], logs: [sign(-90)]))
        // The heaviest sign counts on its own, after its urgent note has gone.
        let soaking = CycleDayLog(day: CycleFixture.day(-2), bleedingSigns: [.soakingHourly])
        #expect(asks([], logs: [soaking], natural: false))
    }
}
