import Domain
import Foundation
import GarminImport
import Testing

private actor GarminJournal: DiagnosticSink {
    var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { events.append(event) }
}

private struct TimeoutGarminTransport: GarminTransport {
    func send(_ request: GarminHTTPRequest) async throws -> GarminHTTPResponse {
        throw URLError(.timedOut)
    }
}

private struct EmptyGarminTransport: GarminTransport {
    func send(_ request: GarminHTTPRequest) async throws -> GarminHTTPResponse {
        if request.path == GarminEndpoint.tokenPath {
            return GarminHTTPResponse(status: 200, body: Data("token".utf8))
        }
        return GarminHTTPResponse(status: 204)
    }
}

private struct FailingGarminCache: GarminCacheStore {
    func load() async -> GarminCache? { nil }
    func save(_ cache: GarminCache) async throws { throw CocoaError(.fileWriteUnknown) }
}

@Suite("Garmin diagnostic boundaries")
struct GarminDiagnosticTests {
    @Test func rejectionAndTransportFailureAreTyped() async {
        let journal = GarminJournal()
        let transport = FakeGarmin()
        let service = GarminService(
            transport: transport, diagnostics: journal, secrets: MemorySecrets(), cache: MemoryCache(),
            sleep: { _ in }
        )
        await #expect(throws: GarminAccountError.keyRejected) {
            try await service.connect(key: "wrong-key-0123456789", lifetime: .oneYear)
        }
        let timeoutService = GarminService(
            transport: TimeoutGarminTransport(), diagnostics: journal, secrets: MemorySecrets(), cache: MemoryCache()
        )
        await #expect(throws: GarminAccountError.offline) {
            try await timeoutService.connect(key: "valid-key-0123456789", lifetime: .oneYear)
        }
        #expect(await journal.events.map(\.outcome) == [
            .failed(reason: .unauthorized), .failed(reason: .transport)
        ])
    }

    @Test func emptyPartialPersistenceAndRetryStayCorrelated() async throws {
        let journal = GarminJournal()
        let transport = FakeGarmin()
        let secrets = MemorySecrets(key: GarminStoredKey(
            value: "valid-key-0123456789", lifetime: .oneYear, savedAt: fixtureNow
        ))
        for suffix in ["/splits"] {
            await transport.respond(to: suffix, with: GarminHTTPResponse(status: 204))
        }
        // A 204 from every data endpoint is a successful empty sync.
        let emptyTransport = EmptyGarminTransport()
        let emptyService = GarminService(
            transport: emptyTransport, diagnostics: journal, secrets: secrets, cache: MemoryCache(),
            clock: { fixtureNow }, calendar: utcCalendar, sleep: { _ in }
        )
        _ = try await emptyService.sync { _ in }
        #expect(await journal.events.last?.outcome == .empty)
        // The next service uses a fresh journal to check correlation within each attempt.
        let syncJournal = GarminJournal()
        await transport.setActivityPage(start: 0, body: Data("[]".utf8))
        let service = GarminService(
            transport: transport, diagnostics: syncJournal, secrets: secrets, cache: FailingGarminCache(),
            clock: { fixtureNow }, calendar: utcCalendar, sleep: { _ in }
        )
        _ = try await service.sync { _ in }
        let first = await syncJournal.events
        let firstSync = try #require(first.last { $0.operation == .garminSync })
        #expect(firstSync.outcome == .partial)
        #expect(first.contains { $0.operation == .garminPersistence && $0.outcome == .failed(reason: .persistence) })
        #expect(first.allSatisfy { $0.attemptID == firstSync.attemptID })
        await transport.setActivityPage(start: 0, body: Data("[{}, {}]".utf8))
        _ = try await service.sync { _ in }
        let second = try #require(await syncJournal.events.last { $0.operation == .garminSync })
        #expect(second.attemptID != firstSync.attemptID)
        #expect(second.outcome == .partial)
        #expect(second.counts?.skipped == 2)
    }
}
