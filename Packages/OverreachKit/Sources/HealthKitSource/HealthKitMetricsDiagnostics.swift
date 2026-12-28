import Domain
import Foundation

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
        try await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: { try await performMenstrualEvents(in: range) })
    }
}
