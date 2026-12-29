import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

private actor WorkoutJournal: DiagnosticJournal {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
    func clear() { entries = [] }
}

@MainActor
private final class DiagnosticDraftStore: WorkoutDraftStore {
    var data: Data?
    var fails = false
    var cancels = false
    func readDraft() throws -> Data? {
        if cancels { throw CancellationError() }
        if fails { throw CocoaError(.fileReadUnknown) }
        return data
    }
    func writeDraft(_ data: Data?) throws {
        if cancels { throw CancellationError() }
        if fails { throw CocoaError(.fileWriteUnknown) }
        self.data = data
    }
}

private struct DeniedAlerts: RestAlertScheduler {
    func scheduleRestEnd(at date: Date, title: String, body: String) async -> DiagnosticOutcome {
        .failed(reason: .permissionDenied)
    }
    func cancelRestEnd() async {}
}

private actor FailingCompletionStore: WorkoutRepository {
    var fails = true
    var saved: [StrengthSession] = []
    func allowSave() { fails = false }
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { saved }
    func save(_ session: StrengthSession) throws {
        if fails { throw CocoaError(.fileWriteUnknown) }
        saved.append(session)
    }
    func deleteSession(id: UUID) { saved.removeAll { $0.id == id } }
}

@MainActor
struct WorkoutDiagnosticsTests {
    private func waitFor(_ journal: WorkoutJournal, _ operation: DiagnosticOperation,
                         _ outcome: DiagnosticOutcome) async -> Bool {
        for _ in 0..<1000 {
            if await journal.events().contains(where: { $0.operation == operation && $0.outcome == outcome }) {
                return true
            }
            await Task.yield()
        }
        return false
    }

    @Test func readFailuresAndCancellationAreDistinguished() async {
        let store = TestStore(exercises: [])
        let draft = DiagnosticDraftStore()
        let journal = WorkoutJournal()
        draft.fails = true
        let model = WorkoutModel(workouts: store, exercises: store, progression: store,
                                 draftStore: draft, diagnostics: journal)
        #expect(await waitFor(journal, .workoutDraftRead, .failed(reason: .persistence)))
        draft.fails = false
        draft.cancels = true
        model.retryDraftAccess()
        #expect(await waitFor(journal, .workoutDraftRead, .cancelled))
    }

    @Test func failedDraftRetryResumeAndCompletionAreRecorded() async throws {
        let exercise = Exercise(name: "Private exercise", primaryMuscles: [.chest], equipment: .barbell)
        let store = TestStore(exercises: [exercise])
        let draft = DiagnosticDraftStore()
        let journal = WorkoutJournal()
        let model = WorkoutModel(workouts: store, exercises: store, progression: store,
                                 draftStore: draft, diagnostics: journal)
        draft.fails = true
        model.start(name: "Private session")
        #expect(await waitFor(journal, .workoutDraftSave, .failed(reason: .persistence)))
        draft.fails = false
        model.retryDraftAccess()
        #expect(await waitFor(journal, .workoutDraftSave, .succeeded))
        await model.add(exercise)
        let row = try #require(model.exercises.first)
        model.setDone(true, set: row.sets[0].id, in: row.id)
        #expect(await waitFor(journal, .workoutLog, .succeeded))
        let resumed = WorkoutModel(workouts: store, exercises: store, progression: store,
                                   draftStore: draft, diagnostics: journal)
        await resumed.resumeSavedWorkout()
        #expect(await waitFor(journal, .workoutResume, .succeeded))
        #expect(await resumed.finish())
        #expect(await waitFor(journal, .workoutCompletion, .succeeded))
        #expect(await waitFor(journal, .workoutDraftClear, .succeeded))
        let encoded = try JSONEncoder().encode(await journal.events())
        let text = try #require(String(data: encoded, encoding: .utf8))
        #expect(!text.contains("Private"))
    }

    @Test func alertDenialAndCancellationRemainDistinct() async throws {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let store = TestStore(exercises: [exercise])
        let journal = WorkoutJournal()
        let model = WorkoutModel(workouts: store, exercises: store, progression: store,
                                 restAlerts: DeniedAlerts(), diagnostics: journal)
        model.start()
        await model.add(exercise)
        let row = try #require(model.exercises.first)
        model.setDone(true, set: row.sets[0].id, in: row.id)
        await model.rest.alertsSettled()
        model.rest.skip()
        await model.rest.alertsSettled()
        let outcomes = await journal.events().filter { $0.operation == .restAlert }.map(\.outcome)
        #expect(outcomes == [.failed(reason: .permissionDenied), .cancelled])
    }

    @Test func failedCompletionCanBeRetried() async throws {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let store = TestStore(exercises: [exercise])
        let workouts = FailingCompletionStore()
        let journal = WorkoutJournal()
        let model = WorkoutModel(workouts: workouts, exercises: store, progression: store, diagnostics: journal)
        model.start()
        await model.add(exercise)
        let row = try #require(model.exercises.first)
        model.setDone(true, set: row.sets[0].id, in: row.id)
        #expect(!(await model.finish()))
        #expect(model.isSessionActive)
        #expect(await waitFor(journal, .workoutCompletion, .failed(reason: .persistence)))
        await workouts.allowSave()
        #expect(await model.finish())
        #expect(await waitFor(journal, .workoutCompletion, .succeeded))
        #expect(await workouts.saved.count == 1)
    }
}
