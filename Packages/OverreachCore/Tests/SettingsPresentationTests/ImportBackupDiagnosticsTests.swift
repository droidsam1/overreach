import Domain
import Fixtures
import Foundation
import SettingsPresentation
import Testing

private actor ImportJournal: DiagnosticSink {
    var events: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { events.append(event) }
}

private struct InvalidCSV: TrainingHistoryImporter {
    func preview(csv: String, weightUnit: WeightUnit, catalog: [Exercise]) throws -> ImportPreview {
        throw HistoryImportError.missingColumns([csv])
    }
}

private struct PartialCSV: TrainingHistoryImporter {
    let sessions: [StrengthSession]
    func preview(csv: String, weightUnit: WeightUnit, catalog: [Exercise]) throws -> ImportPreview {
        ImportPreview(sessions: sessions, newExercises: [], skippedLines: [3])
    }
}

private actor FailingBatchStore: WorkoutRepository {
    var batches = 0
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { [] }
    func save(_ session: StrengthSession) throws {}
    func save(_ sessions: [StrengthSession]) throws {
        batches += 1
        if batches > 1 { throw CocoaError(.fileWriteUnknown) }
    }
    func deleteSession(id: UUID) throws {}
}

private actor PartiallyFailingStore: WorkoutRepository {
    private var saved: [StrengthSession] = []
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { saved }
    func save(_ session: StrengthSession) throws {
        guard saved.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        saved.append(session)
    }
    func deleteSession(id: UUID) throws {}
}

private struct UnusedBackupService: BackupService {
    var partialRestore = false
    func isConfigured() async -> Bool { false }
    func folderName() async -> String? { nil }
    func configure(folder: URL) async throws {}
    func backUp(now: Date) async throws -> BackupSummary { throw BackupError.notConfigured }
    func backUpIfConfigured(now: Date) async -> Bool { false }
    func exportData(now: Date) async throws -> Data { Data() }
    func latestBackup() async throws -> BackupDocument? { nil }
    func restore(from data: Data) async throws -> BackupSummary {
        if partialRestore { throw BackupRestoreFailure.partial }
        throw BackupError.notConfigured
    }
    func hasUserData() async throws -> Bool { false }
}

@MainActor
struct ImportBackupDiagnosticsTests {
    @Test func malformedCSVAndCancelledPickerContainNoInput() async throws {
        let journal = ImportJournal()
        let store = TestStore()
        let model = ImportModel(importer: InvalidCSV(), workouts: store, exercises: store, diagnostics: journal)
        await model.pickerCancelled()
        await model.load(fileData: Data("private-path-token".utf8))
        let events = await journal.events
        #expect(events.map(\.operation) == [.historyImportFile, .historyImportFile, .historyImportPreview])
        #expect(events.map(\.outcome) == [.cancelled, .succeeded, .failed(reason: .decoding)])
        #expect(events[1].attemptID == events[2].attemptID)
        let encoded = try JSONEncoder().encode(events)
        let json = try #require(String(data: encoded, encoding: .utf8))
        #expect(!json.contains("private-path-token"))
    }

    @Test func interruptedImportReportsPartialCommit() async {
        let journal = ImportJournal()
        let store = TestStore()
        let session = StrengthSession(name: "Private", startedAt: .now, entries: [])
        let model = ImportModel(importer: PartialCSV(sessions: Array(repeating: session, count: 101)),
                                workouts: FailingBatchStore(), exercises: store, diagnostics: journal)
        await model.load(fileData: Data("csv".utf8))
        await model.confirm()
        let events = await journal.events
        #expect(events.map(\.outcome) == [.succeeded, .partial, .partial])
        #expect(Set(events.map(\.attemptID)).count == 1)
        #expect(events.last?.counts?.decoded == 100)
    }

    @Test func failureWithinFirstBatchReportsSavedSessions() async {
        let journal = ImportJournal()
        let sessions = [
            StrengthSession(name: "First", startedAt: .now),
            StrengthSession(name: "Second", startedAt: .now)
        ]
        let model = ImportModel(importer: PartialCSV(sessions: sessions), workouts: PartiallyFailingStore(),
                                exercises: TestStore(), diagnostics: journal)
        await model.load(fileData: Data("csv".utf8))
        await model.confirm()
        let event = await journal.events.last
        #expect(event?.outcome == .partial)
        #expect(event?.counts?.decoded == 1)
    }

    @Test func partialRestoreNoticeLinksToTheAttempt() async throws {
        let journal = ImportJournal()
        let model = BackupModel(service: UnusedBackupService(partialRestore: true), diagnostics: journal)
        await model.prepareRestore(fileData: try BackupCodec.encode(BackupDocument(createdAt: .now)))
        await model.confirmRestore()
        let events = await journal.events
        #expect(events.last?.outcome == .partial)
        #expect(events.last?.attemptID == model.diagnosticAttemptID)
        #expect(model.message == "Restore stopped. Some data was already restored. You can safely restore again.")
    }

    @Test func invalidBackupAndCancelledPickerAreRecorded() async {
        let journal = ImportJournal()
        let model = BackupModel(service: UnusedBackupService(), diagnostics: journal)
        await model.pickerCancelled(false)
        await model.prepareRestore(fileData: Data("private-backup-token".utf8))
        let events = await journal.events
        #expect(events.map(\.operation) == [.backupFile, .backupFile, .backupPreview])
        #expect(events.map(\.outcome) == [.cancelled, .succeeded, .failed(reason: .decoding)])
        #expect(events[1].attemptID == events[2].attemptID)
    }
}
