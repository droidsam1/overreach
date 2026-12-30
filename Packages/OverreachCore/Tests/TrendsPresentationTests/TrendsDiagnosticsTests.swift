import Domain
import Foundation
import Testing
import TrendsPresentation

private actor TrendsJournal: DiagnosticSink {
    var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func outcomes() -> [DiagnosticOutcome] {
        entries.filter { $0.operation == .trendsLoad }.map(\.outcome)
    }
}

private struct BrokenMetrics: MetricsSource {
    let kind = DataSourceKind.appleHealth
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) throws -> [DailyMetrics] { throw CancellationError() }
    func runs(from start: Date, to end: Date) throws -> [RunActivity] { throw CancellationError() }
}

@MainActor
struct TrendsDiagnosticsTests {
    @Test func emptyAndUnavailableSources() async {
        let journal = TrendsJournal()
        await RecoveryProgressModel(sources: [], diagnostics: journal).load()
        await RecoveryProgressModel(sources: [BrokenMetrics()], diagnostics: journal).load()
        #expect(await journal.outcomes() == [.empty, .failed(reason: .unavailable)])
    }
}
