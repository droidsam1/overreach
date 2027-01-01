import Analytics
import Domain
import Testing

@Suite("Luteal boundary from LH tests")
struct LutealBoundaryTests {
    private typealias Fixture = CycleFixture

    private func test(_ offset: Int, _ result: LHTestResult = .positive) -> CycleDayLog {
        CycleDayLog(day: Fixture.day(offset), lhTest: result)
    }

    /// Two 28-day cycles, the current one starting on day −20.
    private let events = CycleFixture.bleeding(CycleFixture.starts([28, 28], lastStart: -20))

    private func phase(
        on offset: Int, _ logs: [CycleDayLog], mode: CycleTrackingMode = .naturalCycle
    ) -> CyclePhase? {
        CyclePhaseEstimator.estimate(
            on: Fixture.day(offset), events: events, logs: logs, mode: mode, calendar: Fixture.calendar
        )?.phase
    }

    private func range(
        _ logs: [CycleDayLog], lengths: [Int] = [28, 28], lastStart: Int = -20, age: Int? = 30,
        mode: CycleTrackingMode = .naturalCycle, paused: Bool = false
    ) -> NextPeriodPrediction.Result {
        NextPeriodPrediction.predict(
            history: Fixture.history(lengths, lastStart: lastStart, logs: logs),
            birthYear: age.map(Fixture.birthYear), mode: mode, pregnancyOrBreastfeeding: paused,
            calendar: Fixture.calendar
        ).result
    }

    private func dates(_ result: NextPeriodPrediction.Result) -> ClosedRange<CalendarDay>? {
        if case .range(let value) = result { value.dates } else { nil }
    }

    // MARK: Boundary

    @Test func lutealFromTwoDaysAfterThePositive() {
        // Counting alone, cycle day 16 (−5) is luteal; a positive on −5 moves the boundary to −3.
        #expect(phase(on: -5, []) == .luteal)
        let logs = [test(-5)]
        #expect(phase(on: -5, logs) == .follicular)
        #expect(phase(on: -4, logs) == .follicular)
        #expect(phase(on: -3, logs) == .luteal)
    }

    @Test func anEarlyPositiveMovesItEarlier() {
        #expect(phase(on: -9, []) == .follicular)
        #expect(phase(on: -9, [test(-11)]) == .luteal)
    }

    @Test func lateLutealWithinFiveDaysOfTheStartTheTestPredicts() {
        // P + 13 is the predicted start.
        #expect(phase(on: 1, [test(-6)]) == .luteal)
        #expect(phase(on: 2, [test(-6)]) == .lateLuteal)
        #expect(phase(on: 10, [test(-6)]) == .lateLuteal)
        #expect(phase(on: 11, [test(-6)]) == .unknown)
    }

    @Test func misleadingTestsMoveNothing() {
        let tooMany = [test(-6), test(-5), test(-4), test(-3)]
        let again = [test(-6), test(-5, .negative), test(-4)]
        for offset in -10...0 {
            #expect(phase(on: offset, tooMany) == phase(on: offset, []))
            #expect(phase(on: offset, again) == phase(on: offset, []))
        }
        #expect(dates(range(tooMany)) == dates(range([])))
        #expect(dates(range(again)) == dates(range([])))
    }

    @Test func missingNegativeAndOlderTestsMoveNothing() {
        for logs in [[], [test(-6, .negative)], [test(-30)]] {
            #expect(phase(on: -5, logs) == .luteal)
        }
    }

    @Test func noBoundaryOutsideANaturalCycle() {
        let logs = [test(-6)]
        for mode in CycleTrackingMode.allCases where mode != .naturalCycle {
            #expect(phase(on: 0, logs, mode: mode) == nil)
            let history = Fixture.history([28, 28], lastStart: -20, logs: logs)
            #expect(LutealBoundary.positive(history: history, mode: mode) == nil)
            #expect(range(logs, mode: mode) == .unavailable(.notNaturalCycle))
        }
        let history = Fixture.history([28, 28], lastStart: -20, logs: logs)
        #expect(LutealBoundary.positive(history: history, mode: .naturalCycle, pregnancyOrBreastfeeding: true) == nil)
        #expect(range(logs, paused: true) == .unavailable(.notNaturalCycle))
    }

    @Test func pastCyclesUseTheirOwnTest() {
        // In the cycle from −48, a positive on −30 makes −32 follicular though counting says luteal.
        #expect(phase(on: -32, []) == .luteal)
        #expect(phase(on: -32, [test(-30)]) == .follicular)
        #expect(phase(on: -28, [test(-30)]) == .luteal)
    }

    // MARK: Next period

    @Test func fromTheTestTenToSeventeenDaysLater() {
        #expect(dates(range([test(-6)])) == Fixture.day(4)...Fixture.day(11))
    }

    @Test func theTestAppliesFromTwoDaysAfterIt() {
        #expect(dates(range([test(-1)])) == dates(range([])))
        #expect(dates(range([test(-2)])) == Fixture.day(8)...Fixture.day(15))
    }

    @Test func ageAndHistoryDoNotBlockButDatesKeepTheirLimits() {
        let expected = Fixture.day(4)...Fixture.day(11)
        #expect(dates(range([test(-6)], age: nil)) == expected)
        #expect(dates(range([test(-6)], age: 17)) == expected)
        #expect(dates(range([test(-6)], lengths: [50, 50])) == expected)
        #expect(range([test(-6)], lengths: []) == .unavailable(.noCompleteCycle))
        #expect(range([test(-6)], age: 49) == .unavailable(.fromAge50))
    }

    @Test func threePersonalLutealLengthsReplaceThePrior() {
        // Starts at −104, −76, −48 and −20; each positive 12 days before the next start.
        let past = [test(-88), test(-60), test(-32)]
        let two = range(Array(past.dropFirst()) + [test(-6)], lengths: [28, 28, 28])
        #expect(dates(two) == Fixture.day(4)...Fixture.day(11))
        // n = 3, median 12: s² = 3 · 2.4² / 5, half = 1.476 · s · √(4/3) = 3.17, so 8…16 days after the test.
        #expect(dates(range(past + [test(-6)], lengths: [28, 28, 28])) == Fixture.day(2)...Fixture.day(10))
    }

    @Test func cyclesOlderThanTheLatestSixGiveNoPersonalLength() {
        // Starts at −248, −188, then every 28 days to −20. The unanswered 60-day cycle is too old to be flagged.
        let lengths = [60, 28, 28, 28, 28, 28, 28]
        let logs = [test(-232), test(-60), test(-32), test(-6)]
        #expect(dates(range(logs, lengths: lengths)) == Fixture.day(4)...Fixture.day(11))
    }

    @Test func afterTheRangeItIsLate() {
        guard case .late(let passed) = range([test(-18)]) else {
            Issue.record("Not late")
            return
        }
        #expect(passed.dates == Fixture.day(-8)...Fixture.day(-1))
        #expect(passed.isFromLHTest && passed.evidence == LutealBoundary.evidence)
    }

    // MARK: Baselines

    @Test func baselineWindowsFollowTheRefinedBoundary() {
        let regular = CycleFixture.bleeding(CycleFixture.starts([28, 28, 28], lastStart: -16))
        let window = { (logs: [CycleDayLog]) in
            CycleContext(mode: .naturalCycle, events: regular, logs: logs)
                .estimate(on: Fixture.today, calendar: Fixture.calendar)?.usableWindow
        }
        #expect(window([]) == .luteal)
        #expect(window([test(-1)]) == .follicular)
    }
}
