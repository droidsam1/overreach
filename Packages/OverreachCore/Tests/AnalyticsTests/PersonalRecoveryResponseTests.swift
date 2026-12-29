import Analytics
import Domain
import Foundation
import Testing

struct PersonalRecoveryResponseTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let cutoff = CalendarDay(year: 2026, month: 8, day: 1)
    private let key = PersonalRecoveryResponse.Key(
        source: "watch", protocolID: "overnight", trainingPhase: "base",
        cycleContext: "not-applicable", fitnessBand: "stable", sleepOpportunity: "usual"
    )

    @Test func separatesLagsAndMetricsAgainstMatchedRest() throws {
        let days = fixture()
        let first = PersonalRecoveryResponse.compare(days: days, before: cutoff, lag: 1, metric: .overnightRMSSD,
                                                     calendar: calendar)
        let second = PersonalRecoveryResponse.compare(days: days, before: cutoff, lag: 2, metric: .overnightRMSSD,
                                                      calendar: calendar)
        let pulse = PersonalRecoveryResponse.compare(days: days, before: cutoff, lag: 1, metric: .restingPulse,
                                                     calendar: calendar)
        #expect(try #require(first.runs).medianDifference == -10)
        #expect(try #require(first.heavyLegs).medianDifference == -20)
        #expect(try #require(second.runs).medianDifference == -4)
        #expect(try #require(second.heavyLegs).medianDifference == -8)
        #expect(try #require(pulse.runs).medianDifference == 2)
        #expect(try #require(pulse.heavyLegs).medianDifference == 4)
        #expect(try #require(first.runs).count == 2)
        #expect(try #require(first.heavyLegs).count == 2)
        #expect(try #require(first.runs).lowerQuartile == -10)
    }

    @Test func rejectsMissingConfoundedChangedAndUnmatchedWindows() {
        let days = fixture()
        let changed = PersonalRecoveryResponse.Key(
            source: "other", protocolID: "overnight", trainingPhase: "base",
            cycleContext: "not-applicable", fitnessBand: "stable", sleepOpportunity: "usual"
        )
        let blocked = days.map { day -> PersonalRecoveryResponse.Day in
            .init(day: day.day, key: changed, exposure: day.exposure, confirmedRest: day.confirmedRest,
                  confounded: true, rmssd: day.rmssd, pulse: day.pulse)
        }
        let noRest = days.map { day -> PersonalRecoveryResponse.Day in
            .init(day: day.day, key: day.exposure == nil ? changed : key, exposure: day.exposure,
                  confirmedRest: day.confirmedRest, rmssd: day.rmssd, pulse: day.pulse)
        }
        let missing = days.filter { !$0.confirmedRest }
        for input in [blocked, noRest, missing] {
            let result = PersonalRecoveryResponse.compare(days: input, before: cutoff, lag: 1,
                                                          metric: .overnightRMSSD, calendar: calendar)
            #expect(result.runs == nil)
            #expect(result.heavyLegs == nil)
        }
    }

    private func fixture() -> [PersonalRecoveryResponse.Day] {
        let events: [Int: PersonalRecoveryResponse.Exposure] = [
            -42: .familiarRun, -32: .heavyLegs, -22: .familiarRun, -12: .heavyLegs
        ]
        return (-55 ... -1).map { offset in
            let previous = events[offset - 1]
            let earlier = events[offset - 2]
            let heavy = previous == .heavyLegs
            let run = previous == .familiarRun
            let hrv: Double = heavy ? 40 : run ? 45 : earlier == .heavyLegs ? 46 : earlier == .familiarRun ? 48 : 50
            let pulse: Double = heavy ? 64 : run ? 62 : 60
            return .init(day: cutoff.adding(days: offset, calendar: calendar), key: key,
                         exposure: events[offset], confirmedRest: events[offset] == nil,
                         rmssd: hrv, pulse: pulse)
        }
    }
}
