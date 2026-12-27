import Domain
import Fixtures
import Foundation
import Persistence
import Testing

@Suite("Legacy backups in SwiftData")
struct LegacyBackupRestoreTests {
    @Test func frozenV1RestoresAndExportsWithoutDuplicates() async throws {
        let data = Data(FrozenBackupV1.fixture.utf8)
        let original = try BackupCodec.decode(data)
        let container = try PersistenceContainer.make(inMemory: true)
        let store = SwiftDataStore.make(container: container)
        let service = backupService(store)
        let summary = try await service.restore(from: data)
        #expect(summary.sessions == 2)
        #expect(summary.checkIns == 1)
        #expect(summary.progressionSettings == 4)

        // A separate model context must see the committed records before any retry.
        let reader = SwiftDataStore.make(container: container)
        let sessions = try await reader.sessions(from: .distantPast, to: .distantFuture)
        #expect(sessions.map(\.name) == ["Legs", "Push A"])
        #expect(sessions == original.sessions)
        #expect(try await reader.allRoutines() == original.routines)
        #expect(try await reader.profile() == original.profile)
        let settings = try await reader.allProgressionSettings()
        #expect(settings.count == 4)
        for entry in original.progressionSettings {
            #expect(settings[entry.exerciseID] == entry.settings)
        }

        _ = try await service.restore(from: data)
        let exporter = backupService(SwiftDataStore.make(container: container))
        let bytes = try await exporter.exportData(now: original.createdAt)
        let exported = try BackupCodec.decode(bytes)
        #expect(exported.formatVersion == BackupDocument.currentFormatVersion)
        #expect(exported == original)
    }

    private func backupService(_ store: SwiftDataStore) -> RepositoryBackupService {
        RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store,
            routines: store, destination: FolderBackupDestination(), appVersion: "0.1.0"
        )
    }
}
