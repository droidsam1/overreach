import Domain
import Foundation
import Fixtures
import HistoryPresentation
import Testing

private actor HistoryJournal: DiagnosticSink {
    var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func outcomes(_ operation: DiagnosticOperation) -> [DiagnosticOutcome] {
        entries.filter { $0.operation == operation }.map(\.outcome)
    }
}

private struct BrokenHistory: WorkoutRepository {
    func sessions(from start: Date, to end: Date) throws -> [StrengthSession] { throw CancellationError() }
    func save(_ session: StrengthSession) throws { throw CancellationError() }
    func deleteSession(id: UUID) throws { throw CancellationError() }
}

@MainActor
struct HistoryDiagnosticsTests {
    @Test func emptyAndFailedReadsAndDelete() async {
        let store = TestStore()
        let journal = HistoryJournal()
        let empty = HistoryModel(workouts: store, exercises: store, routines: store, diagnostics: journal)
        await empty.load()
        let broken = HistoryModel(workouts: BrokenHistory(), exercises: store, routines: store, diagnostics: journal)
        await broken.load()
        #expect(await broken.delete(.init()) == false)
        #expect(await journal.outcomes(.historyLoad) == [.empty, .partial])
        #expect(await journal.outcomes(.historyDelete) == [.cancelled])
    }
}
