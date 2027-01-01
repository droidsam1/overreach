import Testing
import Domain
import Foundation
@testable import Analytics

struct WithdrawalBleedingTests {
    private let stop = CalendarDay(year: 2026, month: 1, day: 1)
    private func day(_ offset: Int) -> CalendarDay { stop.adding(days: offset) }
    private func event(_ offset: Int, start: Bool = false) -> MenstrualEvent {
        MenstrualEvent(day: day(offset), flow: .heavy, isCycleStart: start)
    }

    @Test func longWithdrawalAndNextPeriod() {
        let events = (3...9).map { event($0, start: $0 == 3) } + [event(31, start: true)]
        let history = CycleHistory(events: events, pausedUntil: stop, contraceptionStopDay: stop, on: day(35))
        #expect(history.events.count == 8)
        #expect(history.starts == [day(31)])
        #expect(history.cycleEvents == [event(31, start: true)])
    }

    @Test func ongoingBleedAndOneDayGaps() {
        let events = [event(-1), event(0, start: true), event(2), event(4), event(6), event(8), event(25)]
        let history = CycleHistory(events: events, contraceptionStopDay: stop, on: day(30))
        #expect(history.starts == [day(25)])
        #expect(history.cycleEvents == [event(25)])
    }

    @Test func urgentSignsRemainVisible() {
        var log = CycleDayLog(day: day(3))
        log.bleedingSigns = [.faintOrDizzy]
        let input = CycleReferral.Input(today: day(3), mode: .naturalCycle, events: [event(3)], logs: [log],
                                        pausedUntil: stop, contraceptionStopDay: stop)
        #expect(CycleReferral.evaluate(input).urgent.contains(.faintWithHeavyBleeding))
    }

    @Test func periodBeforeSwitchIsCounted() {
        var profile = AthleteProfile(cycleTracking: .hormonalContraception)
        profile.applyCyclePause(today: day(0))
        profile.cycleTracking = .naturalCycle
        profile.applyCyclePause(today: day(40), contraceptionStopped: stop)
        #expect(profile.cyclePausedUntil == stop && profile.contraceptionStopDay == stop)
        let history = CycleHistory(events: [event(20, start: true)], pausedUntil: profile.cyclePausedUntil,
                                   contraceptionStopDay: profile.contraceptionStopDay, on: day(40))
        #expect(history.starts == [day(20)])
    }

    @Test func rejectsFutureAndEarlierThanPause() {
        for candidate in [day(-1), day(41)] {
            var profile = AthleteProfile(cycleTracking: .hormonalContraception)
            profile.cyclePausedUntil = stop
            profile.applyCyclePause(today: stop)
            profile.cycleTracking = .off
            profile.applyCyclePause(today: day(10))
            profile.cycleTracking = .naturalCycle
            profile.applyCyclePause(today: day(40), contraceptionStopped: candidate)
            #expect(profile.contraceptionStopDay == nil && profile.cyclePausedUntil == day(40))
        }
    }

    @Test func aBleedAcrossThePauseStillTriggersLongBleeding() {
        let events = (-4...4).map { event($0, start: $0 == -4) }
        let input = CycleReferral.Input(today: day(4), mode: .naturalCycle, events: events,
                                        pausedUntil: stop, contraceptionStopDay: stop)
        #expect(CycleReferral.evaluate(input).discussion.contains(.longBleeding))
    }

    @Test func onlyHormonalOrUnknownPausesAskForADate() {
        for mode in [CycleTrackingMode.pregnancy, .postpartum, .menopause] {
            var profile = AthleteProfile(cycleTracking: mode)
            profile.applyCyclePause(today: stop)
            profile.cycleTracking = .off
            profile.applyCyclePause(today: day(1))
            #expect(!profile.mayAskContraceptionStop)
        }
        var hormonal = AthleteProfile(cycleTracking: .hormonalContraception)
        hormonal.applyCyclePause(today: stop)
        hormonal.cycleTracking = .off
        #expect(hormonal.mayAskContraceptionStop)
        hormonal.fuellingContext = .init()
        hormonal.fuellingContext?.pregnancyOrBreastfeeding = true
        #expect(!hormonal.mayAskContraceptionStop)
    }

    @Test func firstOfferedStartFollowsTheWholeEpisode() {
        let events = [event(3), event(5), event(7)]
        let first = CycleHistory.firstStartAfterContraception(stop: stop, events: events)
        #expect(first == day(10))
    }

    @Test func signsBetweenFlowDaysSurviveThePause() {
        var before = CycleDayLog(day: day(-1))
        before.bleedingSigns = [.flooding]
        var after = CycleDayLog(day: stop)
        after.bleedingSigns = [.largeClots]
        let input = CycleReferral.Input(
            today: stop, mode: .naturalCycle, events: [event(-2), event(0)], logs: [before, after],
            pausedUntil: stop, contraceptionStopDay: stop
        )
        #expect(CycleReferral.evaluate(input).discussion.contains(.heavyBleedingSigns))
    }
}
