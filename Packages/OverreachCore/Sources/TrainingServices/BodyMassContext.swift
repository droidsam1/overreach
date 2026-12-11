import Analytics
import Domain
import Foundation

/// Device-local context only. Callers must opt in before any body-mass source is read (ADR-0059).
public struct BodyMassContext: Sendable {
    private let source: any BodyMassSource

    public init(source: any BodyMassSource) {
        self.source = source
    }

    public func trend(
        profile: AthleteProfile, on day: CalendarDay, calendar: Calendar = .current
    ) async throws -> BodyMassTrend.Result? {
        guard profile.bodyMassTrendEnabled == true else { return nil }
        if let until = profile.intentionalWeightChangeUntil, day <= until { return nil }
        let readings = try await source.bodyMassReadings(in: day.adding(days: -27, calendar: calendar)...day)
        return BodyMassTrend.evaluate(
            readings: readings, on: day, intentionalChangeUntil: profile.intentionalWeightChangeUntil,
            calendar: calendar
        )
    }
}
