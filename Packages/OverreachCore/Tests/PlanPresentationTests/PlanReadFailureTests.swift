import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private struct ReadFailed: Error {}

private struct UnreadableSettings: ProgressionSettingsRepository {
    func progressionSettings(for exerciseID: UUID) async throws -> ProgressionSettings? { throw ReadFailed() }
    func save(_ settings: ProgressionSettings, for exerciseID: UUID) async throws {}
    func deleteProgressionSettings(for exerciseID: UUID) async throws {}
    func allProgressionSettings() async throws -> [UUID: ProgressionSettings] { throw ReadFailed() }
}

private actor ReadJournal: DiagnosticSink {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
}

@MainActor
@Suite("PlanModel read failures")
struct PlanReadFailureTests {
    @Test func warnsWhenTheAnalysisLacksExerciseSettings() async {
        let store = TestStore()
        let journal = ReadJournal()
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: UnreadableSettings(),
                              diagnostics: journal)

        await model.load()

        #expect(await journal.events().contains { $0.operation == .planLoad && $0.outcome == .partial })
        #expect(model.errorMessage == "Some exercise settings could not be read, so this analysis may be incomplete.")
    }
}
