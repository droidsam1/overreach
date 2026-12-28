import Domain
import Foundation
@testable import HealthKitSource
import Testing

private actor Journal: DiagnosticSink {
    var recorded: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { recorded.append(event) }
    func events() -> [DiagnosticEvent] { recorded }
}

private enum FixtureError: Error { case failed }

struct HealthDiagnosticsTests {
    @Test func emptyReadDoesNotInferDenial() async {
        let journal = Journal()
        let trace = HealthDiagnostics(sink: journal, isAvailable: { true })
        let result = await trace.run(.healthRead, isEmpty: { $0.isEmpty }, body: { [Int]() })
        #expect(result.isEmpty)
        let events = await journal.events()
        #expect(events.map(\.outcome) == [.empty])
        #expect(events.first?.counts == nil)
    }

    @Test func unavailableAndErrorsAreRecordedWithoutPayload() async {
        let journal = Journal()
        let unavailable = HealthDiagnostics(sink: journal, isAvailable: { false })
        _ = await unavailable.run(.healthRead, isEmpty: { $0.isEmpty }, body: { [Int]() })
        let trace = HealthDiagnostics(sink: journal, isAvailable: { true })
        for operation in [DiagnosticOperation.healthRead, .healthWrite] {
            do {
                try await trace.run(operation) { () async throws -> Void in throw FixtureError.failed }
                Issue.record("Expected failure")
            } catch {}
        }
        let events = await journal.events()
        #expect(events.map(\.outcome) == [
            .failed(reason: .unavailable), .failed(reason: .unknown), .failed(reason: .persistence),
        ])
        #expect(events.allSatisfy { $0.counts == nil })
    }
}
