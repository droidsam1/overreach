import Analytics
import Domain
import Testing

@Suite("Cycle referrals")
struct CycleReferralTests {
    private typealias Fixture = CycleFixture

    private func log(
        _ offset: Int, flow: LoggedFlow? = nil, signs: Set<BleedingSign>? = nil
    ) -> CycleDayLog {
        CycleDayLog(day: Fixture.day(offset), flow: flow, bleedingSigns: signs)
    }

    private func result(
        mode: CycleTrackingMode = .naturalCycle, events: [MenstrualEvent] = [], logs: [CycleDayLog] = [],
        configure: (inout CycleReferral.Input) -> Void = { _ in }
    ) -> CycleReferral.Result {
        var input = CycleReferral.Input(today: Fixture.today, mode: mode, events: events, logs: logs)
        configure(&input)
        return CycleReferral.evaluate(input, calendar: Fixture.calendar)
    }

    // MARK: Seek care now

    @Test(arguments: [(0, true), (-1, true), (-2, false)])
    func soakingHourlyCountsTodayAndYesterday(offset: Int, urgent: Bool) {
        let logs = [log(offset, signs: [.soakingHourly])]
        #expect(result(logs: logs).urgent == (urgent ? [.soakingHourly] : []))
    }

    @Test func faintNeedsHeavyFlowOrSoaking() {
        #expect(result(logs: [log(0, flow: .medium, signs: [.faintOrDizzy])]).urgent.isEmpty)
        #expect(result(logs: [log(0, flow: .heavy, signs: [.faintOrDizzy])]).urgent == [.faintWithHeavyBleeding])
        #expect(result(logs: [log(0, signs: [.faintOrDizzy, .soakingHourly])]).urgent
            == [.soakingHourly, .faintWithHeavyBleeding])
    }

    @Test func bleedingInPregnancyOrWithTheToggle() {
        let events = Fixture.bleeding([-1])
        #expect(result(mode: .pregnancy, events: events).urgent == [.bleedingInPregnancy(fromToggle: false)])
        #expect(result(mode: .pregnancy, logs: [log(0, flow: .spotting)]).urgent
            == [.bleedingInPregnancy(fromToggle: false)])
        #expect(result(mode: .pregnancy, logs: [log(0)]).urgent.isEmpty)
        let toggled = result(events: events) { $0.pregnancyOrBreastfeeding = true }
        #expect(toggled.urgent == [.bleedingInPregnancy(fromToggle: true)])
        let both = result(mode: .pregnancy, events: events) { $0.pregnancyOrBreastfeeding = true }
        #expect(both.urgent == [.bleedingInPregnancy(fromToggle: false)])
        #expect(result(mode: .postpartum, events: events) { $0.pregnancyOrBreastfeeding = true }.urgent.isEmpty)
        #expect(result(events: events).urgent.isEmpty)
        #expect(result(mode: .pregnancy, events: Fixture.bleeding([-2])).urgent.isEmpty)
    }

    @Test(arguments: [
        BleedingSign.soakingHourly, .largeClots, .doubleProtection, .changingEvery2h, .flooding
    ])
    func aHeavySignWithoutAFlowAnswerIsBleedingInPregnancy(sign: BleedingSign) {
        let logs = [log(-1, signs: [sign])]
        #expect(result(mode: .pregnancy, logs: logs).urgent.contains(.bleedingInPregnancy(fromToggle: false)))
        let toggled = result(logs: logs) { $0.pregnancyOrBreastfeeding = true }
        #expect(toggled.urgent.contains(.bleedingInPregnancy(fromToggle: true)))
        #expect(!result(logs: logs).urgent.contains(.bleedingInPregnancy(fromToggle: false)))
    }

    @Test(arguments: [BleedingSign.faintOrDizzy, .stopsActivities])
    func faintOrPainIsUrgentInPregnancy(sign: BleedingSign) {
        let logs = [log(0, signs: [sign])]
        #expect(result(mode: .pregnancy, logs: logs).urgent == [.faintOrPainInPregnancy(fromToggle: false)])
        let toggled = result(logs: logs) { $0.pregnancyOrBreastfeeding = true }
        #expect(toggled.urgent == [.faintOrPainInPregnancy(fromToggle: true)])
        #expect(result(mode: .postpartum, logs: logs) { $0.pregnancyOrBreastfeeding = true }.urgent.isEmpty)
        #expect(result(logs: logs).urgent.isEmpty)
        #expect(result(mode: .pregnancy, logs: [log(-2, signs: [sign])]).urgent.isEmpty)
    }

    @Test func faintCountsWithHeavyBleedingFromHealthOrTheOtherRecentDay() {
        let faint = [log(0, signs: [.faintOrDizzy])]
        let health = [MenstrualEvent(day: Fixture.day(-1), flow: .heavy, source: .appleHealth)]
        #expect(result(events: health, logs: faint).urgent == [.faintWithHeavyBleeding])
        #expect(result(logs: faint + [log(-1, flow: .heavy)]).urgent == [.faintWithHeavyBleeding])
        #expect(result(logs: faint + [log(-1, signs: [.soakingHourly])]).urgent
            == [.soakingHourly, .faintWithHeavyBleeding])
        #expect(result(logs: faint + [log(-2, flow: .heavy)]).urgent.isEmpty)
    }

    @Test func aPauseDoesNotHideAnUrgentSign() {
        let outcome = result(logs: [log(-1, signs: [.soakingHourly])]) { $0.pausedUntil = Fixture.today }
        #expect(outcome.urgent == [.soakingHourly])
    }

    @Test func nothingWithTrackingOff() {
        let logs = [log(0, flow: .heavy, signs: [.soakingHourly, .largeClots, .flooding, .stopsActivities])]
        let outcome = result(mode: .off, events: Fixture.bleeding([0]), logs: logs)
        #expect(outcome.urgent.isEmpty && outcome.discussion.isEmpty)
    }

    // MARK: Worth discussing

    @Test(arguments: [(8, false), (9, true)])
    func longBleeding(days: Int, expected: Bool) {
        let events = Fixture.bleeding(-20..<(-20 + days))
        #expect(result(events: events).discussion.contains(.longBleeding) == expected)
        #expect(!result(mode: .hormonalContraception, events: events).discussion.contains(.longBleeding))
    }

    @Test func longBleedingOlderThan90DaysIsNotListed() {
        // The window starts 89 days ago: a run ending the day before is out.
        #expect(result(events: Fixture.bleeding(-98..<(-89))).discussion.isEmpty)
        #expect(result(events: Fixture.bleeding(-97..<(-88))).discussion == [.longBleeding])
    }

    /// Starts at −56 and −28: spotting is between periods from 9 days after a start, except in the 3 days before
    /// the next one.
    @Test(arguments: [(-48, false), (-47, true), (-32, true), (-31, false), (-20, false), (-19, true)])
    func spottingBetweenPeriods(offset: Int, expected: Bool) {
        let outcome = result(events: Fixture.bleeding([-56, -28]), logs: [log(offset, flow: .spotting)])
        #expect(outcome.discussion.contains(.bleedingBetweenPeriods) == expected)
    }

    @Test func hormonalSpottingInEachOfThreeBlocks() {
        let logs = [-5, -35, -65].map { log($0, flow: .spotting) }
        let expected = CycleReferral.Discussion.bleedingBetweenPeriodsOnContraception
        #expect(result(mode: .hormonalContraception, logs: logs).discussion == [expected])
        #expect(result(mode: .hormonalContraception, logs: Array(logs.dropLast())).discussion.isEmpty)
        #expect(result(logs: logs).discussion.isEmpty)
    }

    @Test func newHormonalSpottingAfterSixQuietMonths() {
        let expected = CycleReferral.Discussion.bleedingBetweenPeriodsOnContraception
        let spotting = log(-5, flow: .spotting)
        #expect(result(mode: .hormonalContraception, logs: [log(-211), spotting]).discussion == [expected])
        #expect(result(mode: .hormonalContraception, logs: [log(-210), spotting]).discussion.isEmpty)
        let earlier = [log(-211), log(-100, flow: .spotting), spotting]
        #expect(result(mode: .hormonalContraception, logs: earlier).discussion.isEmpty)
    }

    @Test(arguments: [(364, false), (365, true)])
    func bleedingAfterAYear(gap: Int, expected: Bool) {
        let events = Fixture.bleeding([-10 - gap, -10])
        for mode in [CycleTrackingMode.naturalCycle, .menopause] {
            #expect(result(mode: mode, events: events).discussion.contains(.bleedingAfterAYear) == expected)
        }
        #expect(!result(mode: .hormonalContraception, events: events).discussion.contains(.bleedingAfterAYear))
    }

    @Test func anyBleedingAfterAConfirmedYearInMenopause() {
        let logs = [log(-10, flow: .spotting)]
        let confirmed = result(mode: .menopause, logs: logs) { $0.noPeriodForAYear = true }
        #expect(confirmed.discussion == [.bleedingAfterAYear])
        #expect(result(mode: .menopause, logs: logs) { $0.noPeriodForAYear = false }.discussion.isEmpty)
        #expect(result(logs: logs) { $0.noPeriodForAYear = true }.discussion == [.bleedingAfterAYear])
    }

    @Test func theConfirmedYearSurvivesTheSwitchToANaturalCycle() {
        // Logged while in menopause mode, before the switch today ended the pause.
        let outcome = result(events: Fixture.bleeding([-3])) {
            $0.noPeriodForAYear = true
            $0.pausedUntil = Fixture.today
        }
        #expect(outcome.discussion == [.bleedingAfterAYear])
        // Without the answer, bleeding from before the pause makes no gap.
        let unconfirmed = result(events: Fixture.bleeding([-500, -3])) { $0.pausedUntil = Fixture.day(-100) }
        #expect(unconfirmed.discussion.isEmpty)
        let toggled = result(events: Fixture.bleeding([-3])) {
            $0.noPeriodForAYear = true
            $0.pregnancyOrBreastfeeding = true
        }
        #expect(!toggled.discussion.contains(.bleedingAfterAYear))
    }

    @Test func aToggleLeftOnDoesNotHideBleedingAfterMenopauseOrCallItPregnancy() {
        let logs = [log(0, flow: .spotting, signs: [.faintOrDizzy])]
        let outcome = result(mode: .menopause, logs: logs) {
            $0.noPeriodForAYear = true
            $0.pregnancyOrBreastfeeding = true
        }
        #expect(outcome.urgent.isEmpty)
        #expect(outcome.discussion == [.bleedingAfterAYear])
        let gap = result(mode: .menopause, events: Fixture.bleeding([-400, -3])) { $0.pregnancyOrBreastfeeding = true }
        #expect(gap.discussion == [.bleedingAfterAYear])
        #expect(gap.urgent.isEmpty)
    }

    @Test func aToggleLeftOnIsIgnoredOnHormonalContraception() {
        let logs = [-70, -40, -1].map { log($0, flow: .spotting, signs: [.faintOrDizzy]) }
        let outcome = result(mode: .hormonalContraception, logs: logs) { $0.pregnancyOrBreastfeeding = true }
        #expect(outcome.urgent.isEmpty)
        #expect(outcome.discussion == [.bleedingBetweenPeriodsOnContraception])
    }

    @Test func theRequiredHistoryHoldsAYearBeforeTheWindow() {
        #expect(CycleReferral.requiredHistoryDays == 455)
    }

    @Test(arguments: [
        CycleTrackingMode.naturalCycle, .hormonalContraception, .menopause, .pregnancy, .postpartum
    ])
    func twoDifferentHeavySignsAndPainInEveryModeButOff(mode: CycleTrackingMode) {
        let one = [log(-20, signs: [.largeClots]), log(-10, signs: [.largeClots])]
        #expect(result(mode: mode, logs: one).discussion.isEmpty)
        let two = [log(-89, signs: [.largeClots]), log(-10, signs: [.flooding, .stopsActivities])]
        #expect(result(mode: mode, logs: two).discussion == [.heavyBleedingSigns, .painStopsActivities])
        #expect(result(mode: mode, logs: [log(-90, signs: [.stopsActivities])]).discussion.isEmpty)
    }

    @Test(arguments: [(23, 18, true), (24, 18, false), (23, 17, false)])
    func shortCycles(length: Int, age: Int, expected: Bool) {
        let events = Fixture.bleeding(Fixture.starts([28, length, length], lastStart: -5))
        let outcome = result(events: events) { $0.birthYear = Fixture.birthYear(age: age) }
        #expect(outcome.discussion.contains(.shortCycles) == expected)
        #expect(!result(events: events).discussion.contains(.shortCycles))
    }

    @Test func redFlagsNeedConfirmedRecordsAndStartAfterAPause() {
        let absent = CycleReferral.Discussion.redFlag(.absentPeriods)
        #expect(result().discussion.isEmpty)
        #expect(result { $0.cycleRecordsCompleteFrom = Fixture.day(-100) }.discussion == [absent])
        let paused = result {
            $0.cycleRecordsCompleteFrom = Fixture.day(-100)
            $0.pausedUntil = Fixture.day(-20)
        }
        #expect(paused.discussion.isEmpty)
        let toggled = result {
            $0.cycleRecordsCompleteFrom = Fixture.day(-100)
            $0.pregnancyOrBreastfeeding = true
        }
        #expect(toggled.discussion.isEmpty)
    }

    @Test func anIncompleteReadConcludesNothingFromAbsence() {
        let events = Fixture.bleeding([-400, -10])
        let logs = [log(-1, flow: .spotting, signs: [.stopsActivities])]
        let outcome = result(events: events, logs: logs) {
            $0.isComplete = false
            $0.cycleRecordsCompleteFrom = Fixture.day(-200)
        }
        #expect(outcome.discussion == [.painStopsActivities])
    }
}
