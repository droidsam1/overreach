import Domain
import Foundation
import Persistence
import Testing

/// Keeps the "folder" in memory.
private actor MemoryDestination: BackupDestination {
    private(set) var files: [Date: Data] = [:]
    private var configured: Bool

    init(configured: Bool = true) {
        self.configured = configured
    }

    func isConfigured() -> Bool { configured }
    func folderName() -> String? { configured ? "Memory" : nil }
    func configure(folder: URL) { configured = true }
    func write(_ data: Data, at date: Date) { files[date] = data }
    func latest() -> Data? { files.max { $0.key < $1.key }?.value }
    func latest(in folder: URL) -> Data? { latest() }
}

private actor MemoryGarminBackup: GarminBackupStore {
    private var snapshot: GarminBackup

    init(_ snapshot: GarminBackup = GarminBackup()) { self.snapshot = snapshot }

    func backupSnapshot() -> GarminBackup { snapshot }
    func restoreBackup(_ backup: GarminBackup) { snapshot = backup }
}

private func makeService(
    store: InMemoryStore, destination: any BackupDestination, garmin: (any GarminBackupStore)? = nil
) -> RepositoryBackupService {
    RepositoryBackupService(
        workouts: store, exercises: store, checkIns: store, profiles: store, progression: store, routines: store,
        destination: destination, appVersion: "test", garmin: garmin
    )
}

@Suite("Backup service")
struct BackupServiceTests {
    private let custom = Exercise(name: "Zercher Squat", primaryMuscles: [.quadriceps], equipment: .barbell, isCustom: true)

    @Test func routinesAreBackedUpAndRestored() async throws {
        let source = InMemoryStore(exercises: ExerciseCatalog.builtIn + [custom])
        let routine = Routine(name: "Legs", focus: .strength, exerciseIDs: [custom.id])
        await source.save(routine)
        let data = try await makeService(store: source, destination: MemoryDestination()).exportData(now: .now)

        let target = InMemoryStore(exercises: ExerciseCatalog.builtIn)
        _ = try await makeService(store: target, destination: MemoryDestination()).restore(from: data)

        #expect(await target.allRoutines() == [routine])
    }

    private func populatedStore() async -> InMemoryStore {
        let store = InMemoryStore(exercises: ExerciseCatalog.builtIn + [custom])
        await store.save(StrengthSession(
            name: "Legs",
            startedAt: Date(timeIntervalSince1970: 1_790_000_000),
            entries: [ExerciseEntry(exerciseID: custom.id, sets: [WorkoutSet(weightKg: 100, reps: 5)])]
        ))
        await store.save(CheckIn(day: CalendarDay(year: 2026, month: 11, day: 16), energy: 4))
        await store.save(ProgressionSettings(incrementKg: 1.25, focus: .strength), for: custom.id)
        await store.save(AthleteProfile(goal: TrainingGoal(kind: .strength)))
        return store
    }

    @Test func restoresFrozenV1BackupIntoFreshSwiftDataAndExportsSameSnapshot() async throws {
        let fixtureURL = try #require(
            Bundle.module.url(forResource: "frozen-backup-v1", withExtension: "json", subdirectory: "Fixtures")
        )
        let frozenData = try Data(contentsOf: fixtureURL)
        let expected = try BackupCodec.decode(frozenData)
        let store = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        let destination = MemoryDestination()
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store, routines: store,
            destination: destination, appVersion: expected.appVersion
        )

        #expect(try await service.hasUserData() == false)
        let summary = try await service.restore(from: frozenData)
        #expect(summary == expected.summary)
        #expect(try await service.hasUserData())

        let exported = try BackupCodec.decode(await service.exportData(now: expected.createdAt))
        #expect(exported == expected)
    }

    @Test func backUpThenRestoreIntoAFreshStore() async throws {
        let source = await populatedStore()
        let destination = MemoryDestination()
        let summary = try await makeService(store: source, destination: destination)
            .backUp(now: Date(timeIntervalSince1970: 1_790_100_000))
        #expect(summary.sessions == 1)
        #expect(summary.exercises == 1)  // only the custom exercise, not the catalog

        let fresh = InMemoryStore(exercises: ExerciseCatalog.builtIn)
        let restoring = makeService(store: fresh, destination: destination)
        #expect(try await restoring.hasUserData() == false)
        let latest = try #require(await destination.latest())
        _ = try await restoring.restore(from: latest)
        _ = try await restoring.restore(from: latest)  // twice: still no duplicates

        #expect(try await fresh.sessions(from: .distantPast, to: .distantFuture)
            == source.sessions(from: .distantPast, to: .distantFuture))
        #expect(try await fresh.allExercises().count == ExerciseCatalog.builtIn.count + 1)
        #expect(try await fresh.progressionSettings(for: custom.id)?.incrementKg == 1.25)
        #expect(try await fresh.profile().goal?.kind == .strength)
        #expect(try await restoring.hasUserData())
    }

    @Test func doesNotOverwriteAProfileAlreadySetUp() async throws {
        let source = await populatedStore()
        let data = try await makeService(store: source, destination: MemoryDestination()).exportData(now: .now)
        let target = InMemoryStore()
        await target.save(AthleteProfile(goal: TrainingGoal(kind: .hypertrophy)))
        _ = try await makeService(store: target, destination: MemoryDestination()).restore(from: data)
        #expect(try await target.profile().goal?.kind == .hypertrophy)
    }

    @Test func neverReplacesABackupWithAnEmptyOne() async throws {
        let destination = MemoryDestination()
        _ = try await makeService(store: await populatedStore(), destination: destination).backUp(now: .now)

        let empty = makeService(store: InMemoryStore(), destination: destination)
        await #expect(throws: BackupError.wouldOverwriteWithEmpty) {
            try await empty.backUp(now: .now)
        }
        #expect(await empty.backUpIfConfigured(now: .now) == false)
        #expect(try await empty.latestBackup()?.sessions.count == 1)
    }

    @Test func emptyStoreCannotReplaceARoutineOnlyBackup() async throws {
        let destination = MemoryDestination()
        let source = InMemoryStore()
        let routine = Routine(name: "Mobility", kind: .mobility)
        await source.save(routine)
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        _ = try await makeService(store: source, destination: destination).backUp(now: now)

        let fresh = makeService(store: InMemoryStore(exercises: ExerciseCatalog.builtIn), destination: destination)
        #expect(await fresh.backUpIfConfigured(now: now.addingTimeInterval(1)) == false)
        #expect(try await fresh.latestBackup()?.routines == [routine])
    }

    @Test func unreadableBackupsSurviveManualAndAutomaticWrites() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let newer = BackupDocument(formatVersion: BackupDocument.currentFormatVersion + 1, createdAt: now)
        let invalid = Data("{".utf8)
        let cases: [(Data, BackupError)] = [
            (try BackupCodec.encode(newer), .newerFormat(newer.formatVersion)),
            (invalid, .notABackup),
        ]
        for (original, error) in cases {
            let destination = MemoryDestination()
            await destination.write(original, at: now)
            let service = makeService(store: await populatedStore(), destination: destination)

            await #expect(throws: error) {
                try await service.backUp(now: now.addingTimeInterval(1))
            }
            #expect(await service.backUpIfConfigured(now: now.addingTimeInterval(2)) == false)
            #expect(await destination.files == [now: original])
        }
    }

    @Test func garminOnlyBackupIsExportedAndProtectedUntilRestore() async throws {
        let day = CalendarDay(year: 2026, month: 11, day: 27)
        var metrics = DailyMetrics(day: day, sources: [.garmin])
        metrics.setHRV(45, .rmssd)
        let garmin = GarminBackup(metrics: [metrics])
        let destination = MemoryDestination()
        let service = makeService(store: InMemoryStore(), destination: destination, garmin: MemoryGarminBackup(garmin))
        #expect(await service.backUpIfConfigured(now: .now))
        #expect(try await service.latestBackup()?.garmin == garmin)
        let data = try await service.exportData(now: .now)
        #expect(try BackupCodec.decode(data).garmin == garmin)

        let restored = MemoryGarminBackup()
        let fresh = makeService(store: InMemoryStore(), destination: destination, garmin: restored)
        #expect(try await fresh.hasUserData() == false)
        await #expect(throws: BackupError.wouldOverwriteWithEmpty) {
            try await fresh.backUp(now: .now)
        }
        let summary = try await fresh.restore(from: data)
        #expect(summary.garminMetricDays == 1)
        #expect(await restored.backupSnapshot() == garmin)
        #expect(try await fresh.hasUserData())
    }

    @Test func automaticBackupIsSkippedWithoutAFolder() async {
        let service = makeService(store: InMemoryStore(), destination: MemoryDestination(configured: false))
        #expect(await service.backUpIfConfigured(now: .now) == false)
    }
}

@Suite("Folder backup destination")
struct FolderBackupDestinationTests {
    @Test func failedRestoreSurvivesRelaunchUntilTheSameFileIsRestored() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "restore-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let original = BackupDocument(createdAt: date, profile: AthleteProfile(birthYear: 1985))
        // The confirmation flow re-encodes the source, so its bytes can differ from the file.
        let confirmed = try BackupCodec.encode(original)
        let bytes = confirmed + Data("\n".utf8)
        let destination = FolderBackupDestination(defaultsSuite: suite)
        try await destination.configure(folder: folder)
        try await destination.write(bytes, at: date)
        let store = InMemoryStore(profile: AthleteProfile(birthYear: 1990))
        let first = makeService(store: store, destination: destination)
        await #expect(throws: BackupError.profileConflict) { try await first.restore(from: confirmed) }

        let reopened = FolderBackupDestination(defaultsSuite: suite)
        let second = makeService(store: store, destination: reopened)
        let later = date.addingTimeInterval(60)
        #expect(await second.backUpIfConfigured(now: later) == false)
        await #expect(throws: BackupError.wouldOverwriteWithEmpty) { try await second.backUp(now: later) }
        #expect(try await reopened.latest() == bytes)

        // A successful import from another file must not unlock this backup.
        let other = BackupDocument(createdAt: date, profile: AthleteProfile(birthYear: 1990))
        _ = try await second.restore(from: BackupCodec.encode(other))
        #expect(await second.backUpIfConfigured(now: later) == false)
        await store.save(AthleteProfile())
        _ = try await second.restore(from: confirmed)
        #expect(await store.profile() == original.profile)
        let third = makeService(store: store, destination: FolderBackupDestination(defaultsSuite: suite))
        #expect(await third.backUpIfConfigured(now: later))
        #expect(try await third.latestBackup()?.createdAt == later)
    }

    @Test func writesLatestAndKeepsALimitedHistory() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "backup-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let destination = FolderBackupDestination(defaultsSuite: suite, datedCopiesToKeep: 2)
        #expect(await destination.isConfigured() == false)
        #expect(try await destination.latest(in: folder) == nil)
        #expect(await destination.isConfigured() == false)
        try await destination.configure(folder: folder)
        #expect(await destination.isConfigured())
        #expect(try await destination.latest() == nil)

        for day in 0..<4 {
            try await destination.write(Data("backup \(day)".utf8), at: Date(timeIntervalSince1970: 1_790_000_000 + Double(day) * 86_400))
        }
        let latest = try #require(try await destination.latest())
        #expect(String(decoding: latest, as: UTF8.self) == "backup 3")

        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(files.filter { $0.hasPrefix("Overreach-backup-") }.count == 2)
        #expect(files.contains(BackupCodec.fileName))
    }
}
