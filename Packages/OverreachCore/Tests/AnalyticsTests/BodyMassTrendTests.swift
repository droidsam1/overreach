import Analytics
import Domain
import Foundation
import Testing

struct BodyMassTrendTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 11)

    @Test func steadyAndIncreasingMediansDoNotCountAsDeclines() {
        #expect(evaluate([(-27, 80), (-14, 80), (-13, 80), (0, 80)])?.isDeclining == false)
        #expect(evaluate([(-27, 80), (-14, 80), (-13, 82), (0, 82)])?.isDeclining == false)
    }

    @Test func twoPercentDeclineIncludesBothWindowBoundaries() {
        let result = evaluate([(-27, 79), (-14, 81), (-13, 78), (0, 78.8)])
        #expect(result?.isDeclining == true)
        #expect(result?.evidence == EvidenceReference(key: "body-mass-trend", level: .heuristic))
        #expect(evaluate([(-27, 65), (-14, 65), (-13, 63.7), (0, 63.7)])?.isDeclining == true)
        #expect(evaluate([(-27, 80), (-14, 80), (-13, 78.41), (0, 78.41)])?.isDeclining == false)
    }

    @Test func medianResistsAnIsolatedLowReading() {
        #expect(evaluate([(-27, 80), (-14, 80), (-13, 80), (-7, 80), (0, 70)])?.isDeclining == false)
    }

    @Test func sparseAndInvalidReadingsDoNotSupplyAResult() {
        #expect(evaluate([(-27, 80), (-13, 76), (0, 76)]) == nil)
        #expect(evaluate([(-13, 76), (-8, 76), (-4, 76), (0, 76)]) == nil)
        #expect(evaluate([(-28, 80), (-27, 80), (-13, 76), (0, 76), (1, 76)]) == nil)
        #expect(evaluate([(-27, 80), (-14, .nan), (-13, 76), (0, 76)]) == nil)
        #expect(evaluate([(-27, 80), (-14, .infinity), (-13, 76), (0, 76)]) == nil)
        #expect(evaluate([(-27, 80), (-14, 0), (-13, 76), (0, 76)]) == nil)
        #expect(evaluate([(-27, 80), (-14, -80), (-13, 76), (0, 76)]) == nil)
    }

    @Test func intentionalChangeSuppressesTheTrendThroughExpiry() {
        let readings = [(-27, 80.0), (-14, 80), (-13, 76), (0, 76)]
        #expect(evaluate(readings, intentionalChangeUntil: today.adding(days: 1, calendar: calendar)) == nil)
        #expect(evaluate(readings, intentionalChangeUntil: today) == nil)
        let expired = today.adding(days: -1, calendar: calendar)
        #expect(evaluate(readings, intentionalChangeUntil: expired)?.isDeclining == true)
    }

    private func evaluate(
        _ points: [(daysFromToday: Int, kilograms: Double)],
        intentionalChangeUntil: CalendarDay? = nil
    ) -> BodyMassTrend.Result? {
        let readings = points.map {
            BodyMassReading(day: today.adding(days: $0.daysFromToday, calendar: calendar), kilograms: $0.kilograms)
        }
        return BodyMassTrend.evaluate(
            readings: readings, on: today, intentionalChangeUntil: intentionalChangeUntil, calendar: calendar
        )
    }
}
