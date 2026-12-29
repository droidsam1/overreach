import Domain
import Foundation
import Testing
import TodayPresentation

private actor TodayRefreshJournal: DiagnosticSink {
    private(set) var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { events.append(event) }
}

private struct InvalidRecoverySource: MetricsSource {
    let kind = DataSourceKind.garmin
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var day = DailyMetrics(day: range.upperBound, sources: [kind])
        day.sleepSeconds = .nan
        return [day]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

@MainActor
@Suite("Today refresh diagnostics")
struct TodayRefreshDiagnosticsTests {
    @Test func calculationFailureRoutesToItsOwnAttempt() async {
        let journal = TodayRefreshJournal()
        let model = TodayModel(sources: [InvalidRecoverySource()], diagnostics: journal)
        await model.load()
        let events = await journal.events
        #expect(model.nextAction == .retry)
        #expect(model.trainingReadNote != nil)
        #expect(model.diagnosticAttemptID != nil)
        #expect(events.contains {
            $0.attemptID == model.diagnosticAttemptID && $0.operation == .trainingAssessment
                && $0.outcome == .failed(reason: .calculation)
        })
    }

    @Test func cancelledRefreshDoesNotReplaceTheNotice() async {
        let journal = TodayRefreshJournal()
        let model = TodayModel(sources: [InvalidRecoverySource()], diagnostics: journal)
        await model.load()
        let previous = model.diagnosticAttemptID
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await model.load(now: .now.addingTimeInterval(86_400))
        }
        await task.value
        #expect(model.diagnosticAttemptID == previous)
        #expect(model.nextAction == .retry)
        #expect(await journal.events.contains { $0.operation == .trainingAssessment && $0.outcome == .cancelled })
    }
}

private actor PausingRefreshJournal: DiagnosticSink {
    private var armed = false
    private var continuation: CheckedContinuation<Void, Never>?

    func arm() { armed = true }
    func isPaused() -> Bool { continuation != nil }
    func resume() {
        continuation?.resume()
        continuation = nil
    }
    func record(_ event: DiagnosticEvent) async {
        if armed && event.operation == .trainingAssessment {
            armed = false
            await withCheckedContinuation { continuation = $0 }
        }
    }
}

extension TodayRefreshDiagnosticsTests {
    @Test func cancellationDuringJournalWritePreservesVisibleState() async {
        let journal = PausingRefreshJournal()
        let model = TodayModel(sources: [InvalidRecoverySource()], diagnostics: journal)
        await model.load()
        let previous = model.diagnosticAttemptID
        await journal.arm()
        let task = Task { await model.load() }
        while !(await journal.isPaused()) { await Task.yield() }
        task.cancel()
        await journal.resume()
        await task.value
        #expect(model.diagnosticAttemptID == previous)
        #expect(model.nextAction == .retry)
    }
}

private actor PausingRecoverySource: MetricsSource {
    nonisolated let kind = DataSourceKind.garmin
    private var armed = false
    private var continuation: CheckedContinuation<Void, Never>?

    func arm() { armed = true }
    func isPaused() -> Bool { continuation != nil }
    func resume() {
        continuation?.resume()
        continuation = nil
    }
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if armed {
            armed = false
            await withCheckedContinuation { continuation = $0 }
        }
        var day = DailyMetrics(day: range.upperBound, sources: [kind])
        day.sleepSeconds = 28_800
        return [day]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

extension TodayRefreshDiagnosticsTests {
    @Test func cancelledRolloverKeepsThePreviousDayVisible() async {
        let source = PausingRecoverySource()
        let model = TodayModel(sources: [source])
        let now = Date.now
        await model.load(now: now)
        let previous = model.metrics
        let previousAttempt = model.diagnosticAttemptID
        await source.arm()
        let task = Task { await model.load(now: now.addingTimeInterval(86_400)) }
        while !(await source.isPaused()) { await Task.yield() }
        task.cancel()
        await source.resume()
        await task.value
        #expect(model.metrics == previous)
        #expect(model.diagnosticAttemptID == previousAttempt)
        #expect(model.showsReadinessCard)
    }
}
