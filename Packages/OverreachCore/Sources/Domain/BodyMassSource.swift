/// Read-only, separately authorized body mass. Never part of the ordinary recovery permission request.
public protocol BodyMassSource: Sendable {
    func requestBodyMassAccess() async throws
    func bodyMassReadings(in range: ClosedRange<CalendarDay>) async throws -> [BodyMassReading]
}
