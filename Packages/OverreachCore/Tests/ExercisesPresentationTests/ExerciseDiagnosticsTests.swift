import Domain
import Foundation
import ExercisesPresentation
import Fixtures
import Testing

private actor ExerciseJournal: DiagnosticSink {
    var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func outcomes(_ operation: DiagnosticOperation) -> [DiagnosticOutcome] {
        entries.filter { $0.operation == operation }.map(\.outcome)
    }
}

private struct BrokenSettings: ProgressionSettingsRepository {
    func progressionSettings(for exerciseID: UUID) throws -> ProgressionSettings? { throw CancellationError() }
    func save(_ settings: ProgressionSettings, for exerciseID: UUID) throws { throw CancellationError() }
    func deleteProgressionSettings(for exerciseID: UUID) throws { throw CancellationError() }
    func allProgressionSettings() throws -> [UUID: ProgressionSettings] { [:] }
}

@MainActor
struct ExerciseDiagnosticsTests {
    @Test func settingsDistinguishMissingFromFailed() async throws {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let store = TestStore(exercises: [exercise])
        let journal = ExerciseJournal()
        let list = ExercisesModel(workouts: store, exercises: store, progression: store, routines: store,
                                  diagnostics: journal)
        await list.load()
        let settings = try #require(list.settingsEditor(for: exercise.id))
        await settings.load()
        let broken = ExercisesModel(workouts: store, exercises: store, progression: BrokenSettings(),
                                    routines: store, diagnostics: journal)
        await broken.load()
        let brokenSettings = try #require(broken.settingsEditor(for: exercise.id))
        await brokenSettings.load()
        #expect(await journal.outcomes(.exerciseSettingsLoad) == [.empty, .cancelled])
    }
    @Test func failedExerciseSaveIsRecorded() async {
        let store = TestStore()
        let journal = ExerciseJournal()
        let list = ExercisesModel(workouts: store, exercises: store, progression: store, routines: store,
                                  diagnostics: journal)
        await store.setFailing(true)
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        #expect(await list.saveExercise(exercise) == false)
        #expect(await journal.outcomes(.exerciseSave) == [.failed(reason: .persistence)])
    }

}
