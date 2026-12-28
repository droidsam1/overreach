import Domain
import Foundation
import Testing

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func event(
    ago: TimeInterval = 0, outcome: DiagnosticOutcome = .failed(reason: .transport)
) -> DiagnosticEvent {
    DiagnosticEvent(attemptID: UUID(), operation: .garminSync, outcome: outcome, date: now - ago)
}

@Test func diagnosticsKeepSevenDays() {
    let kept = event(ago: DiagnosticRetention.maximumAge)
    let events = [event(ago: DiagnosticRetention.maximumAge + 1), kept, event(ago: -2 * 86_400)]
    #expect(DiagnosticRetention.bounded(events, now: now).events == [kept])
}

@Test func diagnosticsDropTheOldestBeyondTheSizeLimit() {
    let events = (0..<3_000).map { event(ago: TimeInterval(3_000 - $0)) }
    let bounded = DiagnosticRetention.bounded(events, now: now)
    #expect(bounded.data.count <= 256 * 1024)
    #expect(bounded.data.count > 255 * 1024)
    #expect(bounded.events == Array(events.suffix(bounded.events.count)))
    #expect(DiagnosticRetention.decode(bounded.data) == bounded.events)
}

@Test func diagnosticsRoundTripEveryOutcome() {
    let events = [DiagnosticOutcome.succeeded, .empty, .partial, .usedFallback(reason: .rateLimited),
                  .failed(reason: .decoding), .cancelled].map { event(outcome: $0) }
    #expect(DiagnosticRetention.decode(DiagnosticRetention.bounded(events, now: now).data) == events)
}

@Test func diagnosticsSkipUnknownEntriesAndRejectCorruptFiles() throws {
    let known = event()
    let json = try #require(String(data: DiagnosticRetention.bounded([known], now: now).data, encoding: .utf8))
    let later = "[{\"operation\":\"addedLater\"}," + json.dropFirst()
    #expect(DiagnosticRetention.decode(Data(later.utf8)) == [known])
    #expect(DiagnosticRetention.decode(Data("not a journal".utf8)) == nil)
}

private actor RecordingSink: DiagnosticSink {
    var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) async { events.append(event) }
}

@Test func diagnosticAttemptRecordsUnderItsID() async {
    let sink = RecordingSink()
    let attempt = DiagnosticAttempt(.weatherForecast, sink: sink, now: { now })
    await attempt.finish(.empty)
    let expected = DiagnosticEvent(attemptID: attempt.id, operation: .weatherForecast, outcome: .empty, date: now)
    #expect(await sink.events == [expected])
}

@Test func diagnosticsKeepOnlyTheLatestIdenticalHealthDenialPerOperation() {
    func denied(_ operation: DiagnosticOperation, ago: TimeInterval) -> DiagnosticEvent {
        DiagnosticEvent(attemptID: UUID(), operation: operation, outcome: .failed(reason: .permissionDenied),
                        date: now - ago)
    }
    let unrelated = denied(.weatherSetup, ago: 5)
    let other = DiagnosticEvent(attemptID: UUID(), operation: .healthRead, outcome: .empty, date: now - 4)
    let write = denied(.healthWrite, ago: 3)
    let read = denied(.healthRead, ago: 2)
    let retry = denied(.weatherSetup, ago: 1)
    let events = [
        denied(.healthRead, ago: 7), denied(.healthWrite, ago: 6), unrelated, other, write, read, retry,
        denied(.healthRead, ago: 15), denied(.healthRead, ago: -2 * 86_400),
    ]
    let bounded = DiagnosticRetention.bounded(events, now: now)
    #expect(bounded.events == [unrelated, other, write, read, retry])
    #expect(DiagnosticRetention.decode(bounded.data) == bounded.events)
}
