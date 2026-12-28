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
