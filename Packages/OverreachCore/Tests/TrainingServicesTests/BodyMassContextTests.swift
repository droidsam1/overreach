import Domain
import Foundation
import Testing
import TrainingServices

struct BodyMassContextTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 11)

    @Test func disabledAndIntentionalChangeNeverReadTheSource() async throws {
        let source = ContextMassSource()
        let context = BodyMassContext(source: source)
        var profile = AthleteProfile()
        #expect(try await context.trend(profile: profile, on: day) == nil)
        profile.bodyMassTrendEnabled = false
        #expect(try await context.trend(profile: profile, on: day) == nil)
        profile.bodyMassTrendEnabled = true
        profile.intentionalWeightChangeUntil = day
        #expect(try await context.trend(profile: profile, on: day) == nil)
        #expect(await source.ranges.isEmpty)
    }

    @Test func readsOnlyTheComparisonWindowAndExposesTheRuleResult() async throws {
        let source = ContextMassSource()
        let context = BodyMassContext(source: source)
        var profile = AthleteProfile()
        profile.bodyMassTrendEnabled = true
        profile.intentionalWeightChangeUntil = day.adding(days: -1)
        let result = try await context.trend(profile: profile, on: day)
        #expect(result?.isDeclining == true)
        #expect(result?.evidence == EvidenceReference(key: "body-mass-trend", level: .heuristic))
        #expect(await source.ranges == [day.adding(days: -27)...day])
    }
}

private actor ContextMassSource: BodyMassSource {
    var ranges: [ClosedRange<CalendarDay>] = []

    func requestBodyMassAccess() async throws {}

    func bodyMassReadings(in range: ClosedRange<CalendarDay>) async throws -> [BodyMassReading] {
        ranges.append(range)
        return [
            BodyMassReading(day: range.lowerBound, kilograms: 80),
            BodyMassReading(day: range.lowerBound.adding(days: 1), kilograms: 80),
            BodyMassReading(day: range.upperBound.adding(days: -1), kilograms: 77),
            BodyMassReading(day: range.upperBound, kilograms: 77),
        ]
    }
}
