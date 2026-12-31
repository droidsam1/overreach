import Analytics
import Domain
import Testing

@Suite("Fertile window")
struct FertileWindowTests {
    private typealias Fixture = CycleFixture

    private func test(_ offset: Int, _ result: LHTestResult = .positive) -> CycleDayLog {
        CycleDayLog(day: Fixture.day(offset), lhTest: result)
    }

    private func evaluate(
        _ logs: [CycleDayLog], lengths: [Int] = [28, 28], age: Int? = 30, mode: CycleTrackingMode = .naturalCycle,
        paused: Bool = false, isComplete: Bool = true
    ) -> FertileWindow.Result {
        FertileWindow.evaluate(
            history: Fixture.history(lengths, lastStart: -14, logs: logs, isComplete: isComplete),
            birthYear: age.map(Fixture.birthYear), mode: mode, pregnancyOrBreastfeeding: paused,
            calendar: Fixture.calendar
        )
    }

    @Test(arguments: [0, -1, -2])
    func likelyFertileUntilTwoDaysAfter(offset: Int) {
        #expect(evaluate([test(offset)]) == .likelyFertile(Fixture.day(offset)...Fixture.day(offset + 2)))
    }

    @Test func afterwardsItMayHaveBeenFertileFromFiveDaysBefore() {
        #expect(evaluate([test(-3)]) == .mayHaveBeenFertile(Fixture.day(-8)...Fixture.day(-1)))
    }

    @Test func anchoredOnTheFirstPositive() {
        #expect(evaluate([test(-1), test(0)]) == .likelyFertile(Fixture.day(-1)...Fixture.day(1)))
    }

    @Test func neverWithoutAPositiveTestInThisCycle() {
        #expect(evaluate([]) == .unavailable(.noPositiveTest))
        #expect(evaluate([test(-1, .negative)]) == .unavailable(.noPositiveTest))
        #expect(evaluate([test(-20)]) == .unavailable(.noPositiveTest))
        #expect(evaluate([test(1)]) == .unavailable(.noPositiveTest))
    }

    @Test func noneWithUnknownAge() {
        #expect(evaluate([test(0)], age: nil) == .unavailable(.unknownAge))
    }

    @Test func noneUnder18() {
        #expect(evaluate([test(0)], age: 17) == .unavailable(.under18))
        #expect(evaluate([test(0)], age: 18) == .likelyFertile(Fixture.day(0)...Fixture.day(2)))
    }

    @Test func noneFrom50() {
        // Age 49 by the rule that subtracts one is 50 for the upper limit.
        #expect(evaluate([test(0)], age: 49) == .unavailable(.fromAge50))
        #expect(evaluate([test(0)], age: 48) == .likelyFertile(Fixture.day(0)...Fixture.day(2)))
    }

    @Test func noneWithoutACompleteCycle() {
        #expect(evaluate([test(0)], lengths: []) == .unavailable(.noCompleteCycle))
    }

    @Test func withoutAnyStartThereIsNoCycleToCallMisleading() {
        let history = CycleHistory(
            events: [], logs: [test(-3), test(-2), test(-1), test(0)], on: Fixture.today, calendar: Fixture.calendar
        )
        #expect(FertileWindow.evaluate(
            history: history, birthYear: Fixture.birthYear(age: 30), mode: .naturalCycle, calendar: Fixture.calendar
        ) == .unavailable(.noCompleteCycle))
    }

    @Test(arguments: [(20, false), (21, true), (42, true), (43, false)])
    func noneWhenARecentCycleIsOutside21To42(length: Int, allowed: Bool) {
        #expect((evaluate([test(0)], lengths: [28, length, 28]) != .unavailable(.cycleLengthOutOfRange)) == allowed)
    }

    @Test func anUnansweredLongLengthBlocksButAMissedLogDoesNot() {
        #expect(evaluate([test(0)], lengths: [28, 57, 28]) == .unavailable(.cycleLengthOutOfRange))
        // The long cycle closes 28 days before the last start at −14.
        let missed = CycleDayLog(day: Fixture.day(-42), longCycle: .missedLog)
        #expect(evaluate([missed, test(0)], lengths: [28, 57, 28])
            == .likelyFertile(Fixture.day(0)...Fixture.day(2)))
    }

    @Test func moreThanThreePositiveDaysAreMisleading() {
        #expect(evaluate([test(-2), test(-1), test(0)]) != .misleadingTests)
        #expect(evaluate([test(-3), test(-2), test(-1), test(0)]) == .misleadingTests)
    }

    @Test func positiveAgainAfterANegativeIsMisleading() {
        #expect(evaluate([test(-2), test(-1, .negative), test(0)]) == .misleadingTests)
        #expect(evaluate([test(-2, .negative), test(-1), test(0, .negative)]) != .misleadingTests)
    }

    @Test func noneOutsideANaturalCycle() {
        for mode in CycleTrackingMode.allCases where mode != .naturalCycle {
            #expect(evaluate([test(0)], mode: mode) == .unavailable(.notNaturalCycle))
        }
        #expect(evaluate([test(0)], paused: true) == .unavailable(.notNaturalCycle))
        #expect(evaluate([test(0)], isComplete: false) == .unavailable(.incompleteData))
    }
}
