import Analytics
import Domain
import Testing

@Suite("Cycle history and missed logs")
struct CycleHistoryTests {
    private typealias Fixture = CycleFixture

    @Test func regularCyclesAreAllUsable() {
        let history = Fixture.history([28, 30, 29])
        #expect(history.lengths.map(\.days) == [28, 30, 29])
        #expect(history.usableRecentDays == [28, 30, 29])
        #expect(history.missedLogQuestions.isEmpty)
        #expect(history.lastStart == Fixture.day(-5))
    }

    @Test func irregularButPlausibleLengthsAreNotQuestioned() {
        #expect(Fixture.history([26, 35, 29, 31, 28, 33]).missedLogQuestions.isEmpty)
    }

    @Test func oneLengthCannotBeAMissedLog() {
        let history = Fixture.history([70])
        #expect(history.missedLogQuestions.isEmpty)
        #expect(history.usableRecentDays == [70])
        #expect(Fixture.history([]).usableRecentDays.isEmpty)
    }

    @Test(arguments: [(43, false), (44, true)])
    func moreThanFifteenDaysOverTheOthersIsAQuestion(length: Int, asked: Bool) {
        #expect(Fixture.history([28, 28, length]).missedLogQuestions.map(\.days) == (asked ? [length] : []))
    }

    @Test(arguments: [(17, false), (18, true)])
    func oneAndEightTenthsTimesTheOthersIsAQuestion(length: Int, asked: Bool) {
        // Median of the others 10, so the ratio applies well before the 15 days.
        let history = CycleHistory(
            events: Fixture.bleeding([-100, -100 + 10, -100 + 20, -80 + length]).map { event in
                var start = event
                start.isCycleStart = true
                return start
            },
            on: Fixture.today, calendar: Fixture.calendar
        )
        #expect(history.lengths.map(\.days) == [10, 10, length])
        #expect(history.missedLogQuestions.isEmpty == !asked)
    }

    @Test func aMissedLogIsAskedAboutAndLeftOutButKept() {
        let history = Fixture.history([28, 57, 29])
        #expect(history.missedLogQuestions.map(\.days) == [57])
        #expect(history.usableRecentDays == [28, 29])
        #expect(history.lengths.map(\.days) == [28, 57, 29])
    }

    @Test(arguments: [(LongCycleAnswer.realCycle, [28, 57, 29]), (.missedLog, [28, 29])])
    func theAnswerOnTheClosingStartDecides(answer: LongCycleAnswer, usable: [Int]) {
        let closing = CycleDayLog(day: Fixture.day(-34), longCycle: answer)
        let history = Fixture.history([28, 57, 29], logs: [closing])
        #expect(history.missedLogQuestions.isEmpty)
        #expect(history.usableRecentDays == usable)
    }

    @Test func onlyTheLatestSixAreRead() {
        let history = Fixture.history([90, 28, 28, 28, 28, 28, 28])
        #expect(history.usableRecentDays == [28, 28, 28, 28, 28, 28])
        #expect(history.missedLogQuestions.isEmpty)
    }

    @Test func theGapAcrossAPauseIsNotACycle() {
        // Two cycles, a long pause, then a new start: only the days from the end of the pause are read.
        let history = CycleHistory(
            events: Fixture.bleeding([-300, -272, -244, -40, -12]), pausedUntil: Fixture.day(-45),
            on: Fixture.today, calendar: Fixture.calendar
        )
        #expect(history.lengths.map(\.days) == [28])
        #expect(history.events.count == 2)
    }

    @Test func anIncompleteReadGivesNoStartsOrLengths() {
        let history = Fixture.history([28, 28], isComplete: false)
        #expect(history.starts.isEmpty)
        #expect(history.lengths.isEmpty)
        #expect(!history.events.isEmpty)
    }
}
