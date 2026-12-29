@testable import Analytics
import Domain
import Foundation
import Testing

struct PersonalRecoveryResponseTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let cutoff = CalendarDay(year: 2026, month: 8, day: 1)
    private var window: Range<CalendarDay> { cutoff.adding(days: -90, calendar: calendar)..<cutoff }
    private let key = PersonalRecoveryResponse.Key(
        source: "watch", protocolID: "overnight", trainingPhase: "base",
        cycleContext: "not-applicable", fitnessBand: "stable", sleepOpportunity: "usual"
    )

    @Test func separatesLagsAndMetricsAgainstMatchedRest() throws {
        let days = fixture()
        let first = PersonalRecoveryResponse.evaluate(days: days, window: window, lag: 1, metric: .overnightRMSSD,
                                                     calendar: calendar)
        let second = PersonalRecoveryResponse.evaluate(days: days, window: window, lag: 2, metric: .overnightRMSSD,
                                                      calendar: calendar)
        let pulse = PersonalRecoveryResponse.evaluate(days: days, window: window, lag: 1, metric: .restingPulse,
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
            let result = PersonalRecoveryResponse.evaluate(days: input, window: window, lag: 1,
                                                          metric: .overnightRMSSD, calendar: calendar)
            #expect(result.runs == nil)
            #expect(result.heavyLegs == nil)
        }
    }

    @Test func controlCannotReuseTheExposureOutcomeAsItsBaseline() {
        let days = (-30 ... -10).map { offset -> PersonalRecoveryResponse.Day in
            let values: [Int: Double] = [-20: 50, -17: 45, -14: 50]
            return .init(day: cutoff.adding(days: offset, calendar: calendar), key: key,
                         exposure: offset == -20 ? .familiarRun : nil, confirmedRest: offset != -20,
                         rmssd: values[offset], pulse: nil)
        }
        let result = PersonalRecoveryResponse.evaluate(days: days, window: window, lag: 3,
                                                      metric: .overnightRMSSD, calendar: calendar)
        #expect(result.runs == nil)
    }

    @Test func abstainsWithoutIndependentDiscoveryAndHeldOutPairs() {
        let result = PersonalRecoveryResponse.compare(
            days: fixture(), before: cutoff, split: cutoff.adding(days: -25, calendar: calendar),
            lag: 1, metric: .overnightRMSSD, calendar: calendar
        )
        #expect(result.runs == nil)
        #expect(result.heavyLegs == nil)
    }

    @Test func reportsBothPeriodsWhenIndependentPairsMeetFloors() throws {
        for exposure in [PersonalRecoveryResponse.Exposure.familiarRun, .heavyLegs] {
            let events = Set((0..<12).map { -85 + 4 * $0 } + (0..<6).map { -24 + 4 * $0 })
            let days = (-90 ..< 0).map { offset -> PersonalRecoveryResponse.Day in
                let event = events.contains(offset)
                let after = events.contains(offset - 1)
                return .init(day: cutoff.adding(days: offset, calendar: calendar), key: key,
                             exposure: event ? exposure : nil, confirmedRest: !event,
                             rmssd: after ? 45 : 50, pulse: 60)
            }
            let result = PersonalRecoveryResponse.compare(
                days: days, before: cutoff, split: cutoff.adding(days: -30, calendar: calendar),
                lag: 1, metric: .overnightRMSSD, calendar: calendar
            )
            let series = try #require(exposure == .familiarRun ? result.runs : result.heavyLegs)
            #expect(series.discovery.count == 12)
            #expect(series.heldOut.count == 6)
            #expect(series.discovery.medianDifference == -10)
            #expect(series.heldOut.medianDifference == -10)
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
