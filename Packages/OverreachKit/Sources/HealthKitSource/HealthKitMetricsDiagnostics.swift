import Domain
import Foundation
@preconcurrency import HealthKit

extension HealthKitMetricsSource {
    private var trace: HealthDiagnostics { HealthDiagnostics(sink: diagnostics) }

    public func requestAccess() async throws {
        try await trace.run(.healthAuthorization) { try await performRequestAccess() }
    }

    public func requestBodyMassAccess() async throws {
        try await trace.run(.healthAuthorization) { try await performRequestBodyMassAccess() }
    }

    public func bodyMassReadings(in range: ClosedRange<CalendarDay>) async throws -> [BodyMassReading] {
        try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: {
            try await performBodyMassReadings(in: range)
        })
    }

    public func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: { try await performDailyMetrics(in: range) })
    }

    public func dailyActivity(in range: ClosedRange<CalendarDay>) async throws -> [DailyActivity] {
        try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: { try await performDailyActivity(in: range) })
    }

    public func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: { try await performRuns(from: start, to: end) })
    }

    public func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        do {
            return try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: {
                try await performMenstrualEvents(in: range)
            })
        } catch where Self.meansNoHealth(error) {
            throw CycleSourceUnavailable()
        }
    }

    /// Errors that no retry on this install can clear: no Health data on the device, Health restricted, or a
    /// signature without the HealthKit entitlement, which HealthKit reports as "authorization denied" when asked
    /// (refusing read access in the sheet raises no error). A locked phone and other failures are not here.
    static func meansNoHealth(_ error: any Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == HKErrorDomain, let code = HKError.Code(rawValue: nsError.code) else { return false }
        return [.errorHealthDataUnavailable, .errorHealthDataRestricted, .errorAuthorizationDenied].contains(code)
    }
}
