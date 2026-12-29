import Domain
import Foundation
import Testing
import TrainingServices

private actor RefreshJournal: DiagnosticSink {
    private(set) var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { events.append(event) }
}

private struct RefreshSource: MetricsSource {
    let kind: DataSourceKind
    var fails = false
    var invalid = false

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if fails { throw URLError(.notConnectedToInternet) }
        var day = DailyMetrics(day: range.upperBound, sources: [kind])
        day.sleepSeconds = invalid ? .nan : 28_800
        return [day]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

@Suite("Refresh diagnostics")
struct RefreshDiagnosticsTests {
    private func loader(_ sources: [any MetricsSource]) -> TrainingRecordLoader {
        TrainingRecordLoader(
            sources: sources, activity: [], checkIns: nil, workouts: nil, exercises: nil,
            recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
    }

    @Test func mixedReadsShareTheRefreshID() async {
        let journal = RefreshJournal()
        let trace = DiagnosticTrace(sink: journal)
        let snapshot = await loader([
            RefreshSource(kind: .garmin, fails: true), RefreshSource(kind: .appleHealth)
        ]).load(now: .now, profile: nil, diagnostics: trace)
        let events = await journal.events
        #expect(snapshot.metrics.value.count == 1)
        #expect(events.allSatisfy { $0.attemptID == trace.id })
        #expect(events.contains { $0.operation == .trainingMetrics && $0.outcome == .partial })
        #expect(events.contains { $0.operation == .trainingRuns && $0.outcome == .empty })
    }

    @Test func nonFiniteRecoveryIsAValidationFailure() async {
        let now = Date.now
        let snapshot = await loader([RefreshSource(kind: .garmin, invalid: true)]).load(now: now, profile: nil)
        #expect(throws: CheckedDailyAssessment.Failure.self) {
            try CheckedDailyAssessment.assess(snapshot, profile: nil, now: now, settings: .init(), calendar: .current)
        }
    }

    @Test func cancelledReadsAreMarkedCancelled() async {
        let journal = RefreshJournal()
        let trace = DiagnosticTrace(sink: journal)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = await loader([RefreshSource(kind: .garmin)]).load(now: .now, profile: nil, diagnostics: trace)
        }
        await task.value
        let events = await journal.events
        #expect(!events.isEmpty)
        #expect(events.allSatisfy { $0.outcome == .cancelled })
    }
}
