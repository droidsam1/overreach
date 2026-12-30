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

private struct BrokenWalks: ActivitySource {
    func dailyActivity(in range: ClosedRange<CalendarDay>) throws -> [DailyActivity] { throw CancellationError() }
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
    @Test func walkFailuresAndFailedEditsAreRecorded() async {
        let store = TestStore()
        let journal = HistoryJournal()
        let history = HistoryModel(workouts: store, exercises: store, routines: store,
                                   activitySources: [BrokenWalks()], diagnostics: journal)
        await history.load()
        await history.calendar.load()
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let session = StrengthSession(name: "Session", startedAt: .now, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [WorkoutSet(weightKg: 50, reps: 5)])
        ])
        let editor = history.makeEditor(for: session)
        editor.draft.name = "Edited"
        await store.setFailing(true)
        #expect(await editor.save() == nil)
        #expect(await journal.outcomes(.historyLoad) == [.partial])
        #expect(await journal.outcomes(.historyCalendarLoad) == [.partial])
        #expect(await journal.outcomes(.historyEdit) == [.failed(reason: .persistence)])
    }

}
