import Domain
import Foundation
import SwiftData
import Testing

@testable import Persistence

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
        cycleLogs: store, destination: destination, appVersion: "test", garmin: garmin
    )
}

@Suite("Backup service")
struct BackupServiceTests {
    private let custom = Exercise(name: "Zercher Squat", primaryMuscles: [.quadriceps], equipment: .barbell, isCustom: true)

    @Test func restoresAVersionThirteenProfileWithoutACyclePause() async throws {
        let data = Data(#"{"formatVersion":13,"createdAt":0,"profile":{"cycleTracking":"pregnancy"}}"#.utf8)
        let store = InMemoryStore(exercises: [])
        _ = try await makeService(store: store, destination: MemoryDestination()).restore(from: data)
        let profile = await store.profile()
        #expect(profile.cycleTracking == .pregnancy)
        #expect(!profile.cyclePausePending && profile.cyclePausedUntil == nil)
    }

    @Test func restoresFrozenV15TrialWithoutInferringItsMarker() async throws {
        let url = try #require(
            Bundle.module.url(forResource: "frozen-backup-v15-volume-trial", withExtension: "json",
                              subdirectory: "Fixtures")
        )
        let data = try Data(contentsOf: url)
        let store = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store,
            routines: store, cycleLogs: store, destination: MemoryDestination()
        )
        _ = try await service.restore(from: data)
        let session = try #require(try await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(session.entries.first?.recordedStrengthTarget?.isReducedDay == true)
        #expect(session.entries.first?.recordedStrengthTarget?.isVolumeTrialReduction == nil)
    }

    @Test func restoresReducedTrialMarkersAndOlderUnknownTargets() async throws {
        var target = RecordedExerciseTarget(sets: [], unavailableSetIndices: [])
        target.isVolumeTrialReduction = true
        let entry = ExerciseEntry(exerciseID: custom.id, recordedStrengthTarget: target)
        let session = StrengthSession(name: "Trial", startedAt: .now, entries: [entry])
        let store = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store,
            routines: store, cycleLogs: store, destination: MemoryDestination()
        )
        var document = BackupDocument(createdAt: .now, sessions: [session])
        _ = try await service.restore(from: BackupCodec.encode(document))
        let saved = try #require(try await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.entries.first?.recordedStrengthTarget?.isVolumeTrialReduction == true)
        document.formatVersion = 15
        document.sessions[0].entries[0].recordedStrengthTarget?.isVolumeTrialReduction = nil
        _ = try await service.restore(from: BackupCodec.encode(document))
        let migrated = try #require(try await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(migrated.entries[0].recordedStrengthTarget?.isVolumeTrialReduction == nil)
    }

    @Test func restoresExecutionStandardIntoSwiftData() async throws {
        let session = StrengthSession(name: "Legs", startedAt: .now, entries: [
            ExerciseEntry(exerciseID: custom.id, sets: [
                WorkoutSet(weightKg: 100, reps: 5, differentExecutionStandard: true),
                WorkoutSet(weightKg: 90, reps: 6, differentExecutionStandard: false),
                WorkoutSet(weightKg: 80, reps: 7)
            ])
        ])
        let source = InMemoryStore(exercises: [custom])
        await source.save(session)
        let data = try await makeService(store: source, destination: MemoryDestination()).exportData(now: .now)
        let target = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        let service = RepositoryBackupService(
            workouts: target, exercises: target, checkIns: target, profiles: target, progression: target,
            routines: target, cycleLogs: target, destination: MemoryDestination()
        )
        _ = try await service.restore(from: data)
        let restored = try await target.sessions(from: .distantPast, to: .distantFuture)
        #expect(restored == [session])
    }

    @Test func restoresStrengthAssignmentFromVersionNine() async throws {
        let data = Data("""
        {"formatVersion":9,"createdAt":0,"profile":{"goal":{"kind":"hybrid","priorityLifts":[],
        "strengthSchedule":[{"id":"10000000-0000-0000-0000-000000000001","day":{"year":2026,"month":12,"day":22},
        "routineID":"20000000-0000-0000-0000-000000000002"}]}}}
        """.utf8)
        let store = InMemoryStore(exercises: [])
        _ = try await makeService(store: store, destination: MemoryDestination()).restore(from: data)
        let profile = await store.profile()
        let entry = try #require(profile.goal?.scheduledStrength.first)
        #expect(entry.day == CalendarDay(year: 2026, month: 12, day: 22))
        #expect(entry.routineID == UUID(uuidString: "20000000-0000-0000-0000-000000000002"))
        #expect(entry.originalDay == nil)
    }

    @Test func cycleLogsRoundTripAndAFileWithoutThemKeepsTheDeviceLogs() async throws {
        let log = CycleDayLog(day: CalendarDay(year: 2026, month: 12, day: 2), flow: .medium, isPeriodStart: true)
        let source = InMemoryStore(exercises: ExerciseCatalog.builtIn)
        let empty = try await makeService(store: source, destination: MemoryDestination()).exportData(now: .now)
        await source.save(log)
        let data = try await makeService(store: source, destination: MemoryDestination()).exportData(now: .now)

        let target = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        let kept = CycleDayLog(day: CalendarDay(year: 2026, month: 11, day: 3), flow: .light)
        try await target.save(kept)
        let service = RepositoryBackupService(
            workouts: target, exercises: target, checkIns: target, profiles: target, progression: target,
            routines: target, cycleLogs: target, destination: MemoryDestination()
        )
        let days = CalendarDay(year: 2026, month: 1, day: 1)...CalendarDay(year: 2026, month: 12, day: 31)

        _ = try await service.restore(from: empty)
        #expect(try await target.cycleLogs(in: days) == [kept])
        _ = try await service.restore(from: data)
        #expect(try await target.cycleLogs(in: days) == [kept, log])
    }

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
            cycleLogs: store, destination: destination, appVersion: expected.appVersion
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
    @Test func writesLatestAndKeepsALimitedHistory() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let suite = "backup-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let destination = FolderBackupDestination(defaultsSuite: suite, datedCopiesToKeep: 2)
        #expect(await destination.isConfigured() == false)
        try await destination.configure(folder: folder)
        #expect(await destination.isConfigured())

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

/// ADR-0073: what a restore does with recommendation logs.
@Suite("Recommendation log restore")
struct RecommendationLogRestoreTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let id = UUID()
    private let log = RecommendationLog(automaticAtStart: false, records: [RecommendationRecord(
            shownAt: Date(timeIntervalSince1970: 1_790_000_000),
            policy: PolicyRevision(family: "strength.next-set-adjustment", revision: 1),
            entryID: UUID(), sourceSetID: UUID(), base: .init(weightKg: 100, reps: 8, targetRPE: 7),
            proposed: .init(weightKg: 90, reps: 8, targetRPE: 7),
            sets: [.init(setID: UUID(), mode: "manual", wasApplied: true, action: "applied")]
    )])

    private func session(_ log: RecommendationLog?) -> StrengthSession {
        StrengthSession(id: id, name: "Push", startedAt: now, recommendationLog: log)
    }

    private func export(_ store: InMemoryStore) async throws -> Data {
        try await makeService(store: store, destination: MemoryDestination()).exportData(now: now)
    }

    private func restore(_ data: Data, into store: InMemoryStore) async throws {
        _ = try await makeService(store: store, destination: MemoryDestination()).restore(from: data)
    }

    private func logs(_ store: InMemoryStore) async -> [RecommendationLog?] {
        await store.sessions(from: .distantPast, to: .distantFuture).map(\.recommendationLog)
    }

    @Test func logsSurviveExportAndRestoreIntoAnEmptyStoreAndGoWithTheWorkout() async throws {
        let source = InMemoryStore(exercises: [])
        await source.save(session(log))
        let target = InMemoryStore(exercises: [])
        try await restore(try await export(source), into: target)
        #expect(await logs(target) == [log])

        await target.deleteSession(id: id)
        let after = try BackupCodec.decode(try await export(target))
        #expect(after.sessions.isEmpty)
    }

    @Test func restoringACopyWithoutALogKeepsTheDeviceLog() async throws {
        let source = InMemoryStore(exercises: [])
        await source.save(session(nil))
        let target = InMemoryStore(exercises: [])
        await target.save(session(log))
        try await restore(try await export(source), into: target)
        #expect(await logs(target) == [log])
    }

    @Test func aReinstallTakesTheBackupRecordingChoiceOnlyIfItNeverChose() async throws {
        var off = AthleteProfile()
        off.setRecordsRecommendations(false, at: now)
        let source = InMemoryStore(exercises: [])
        await source.save(off)
        let data = try await export(source)

        for profile in [AthleteProfile(), AthleteProfile(sex: .female)] {
            let device = InMemoryStore(exercises: [])
            await device.save(profile)
            try await restore(data, into: device)
            #expect(await device.profile().recordsRecommendations == false)
        }

        var chosen = AthleteProfile()
        chosen.setRecordsRecommendations(true, at: now)
        let device = InMemoryStore(exercises: [])
        await device.save(chosen)
        try await restore(data, into: device)
        #expect(await device.profile() == chosen)
    }

    @Test func aReinstallWithRecordingOffStaysOff() async throws {
        let source = InMemoryStore(exercises: [])
        await source.save(AthleteProfile(sex: .male))
        var off = AthleteProfile()
        off.setRecordsRecommendations(false, at: now)
        let device = InMemoryStore(exercises: [])
        await device.save(off)
        try await restore(try await export(source), into: device)
        #expect(await device.profile() == off)
    }
}

/// ADR-0073 against the SwiftData store, which persists each session as an encoded payload.
@Suite("Recommendation log restore into SwiftData")
struct RecommendationLogStoreRestoreTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func service(_ store: SwiftDataStore) -> RepositoryBackupService {
        RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store, routines: store,
            cycleLogs: store, destination: MemoryDestination(), appVersion: "test"
        )
    }

    private func record(revision: Int) -> RecommendationRecord {
        RecommendationRecord(
            shownAt: now, policy: PolicyRevision(family: "strength.next-set-adjustment", revision: revision),
            entryID: UUID(), sourceSetID: UUID(), base: .init(weightKg: 100, reps: 8, targetRPE: 7),
            proposed: .init(weightKg: 90, reps: 8, targetRPE: 7),
            sets: [.init(setID: UUID(), mode: "manual", wasApplied: false, action: "ignored")]
        )
    }

    @Test func restoresAVersionTenSessionWithoutALog() async throws {
        let data = Data("""
        {"formatVersion":10,"createdAt":0,"sessions":[{"id":"30000000-0000-0000-0000-000000000003",
        "name":"Push","startedAt":1000,"source":"app","entries":[{"id":"40000000-0000-0000-0000-000000000004",
        "exerciseID":"50000000-0000-0000-0000-000000000005","sets":[{"id":"60000000-0000-0000-0000-000000000006",
        "kind":"working","weightKg":100,"reps":8,"rpe":8}]}]}],"profile":{"sex":"female"}}
        """.utf8)
        let store = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        _ = try await service(store).restore(from: data)

        let session = try #require(try await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(session.name == "Push")
        #expect(session.entries.first?.sets.first?.weightKg == 100)
        #expect(session.recommendationLog == nil)
        #expect(try await store.profile().recordsRecommendations)
    }

    @Test func aLogWithTwoPolicyRevisionsSurvivesExportAndRestore() async throws {
        let log = RecommendationLog(automaticAtStart: true, records: [record(revision: 1), record(revision: 2)])
        let source = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        try await source.save(StrengthSession(name: "Push", startedAt: now, recommendationLog: log))
        let data = try await service(source).exportData(now: now)

        let target = SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true))
        _ = try await service(target).restore(from: data)

        let restored = try await target.sessions(from: .distantPast, to: .distantFuture)
        #expect(restored.map(\.recommendationLog) == [log])
    }

    @Test func aDamagedStoredSessionIsRepairedAndOtherDeviceLogsAreKept() async throws {
        let container = try PersistenceContainer.make(inMemory: true)
        let store = SwiftDataStore.make(container: container)
        let damaged = StrengthSession(name: "Push", startedAt: now)
        var logged = StrengthSession(
            name: "Legs", startedAt: now.addingTimeInterval(60),
            recommendationLog: RecommendationLog(automaticAtStart: false, records: [record(revision: 1)])
        )
        let log = logged.recommendationLog
        try await store.save(logged)
        let context = ModelContext(container)
        context.insert(SessionRecord(id: damaged.id, startedAt: damaged.startedAt, payload: Data("damaged".utf8)))
        try context.save()

        logged.recommendationLog = nil
        let data = try BackupCodec.encode(BackupDocument(createdAt: now, sessions: [damaged, logged]))
        _ = try await service(store).restore(from: data)

        let restored = try await store.sessions(from: .distantPast, to: .distantFuture)
        #expect(restored.map(\.name) == ["Push", "Legs"])
        #expect(restored.map(\.recommendationLog) == [nil, log])
    }
    @Test func unreadableRecordsAreSkippedWithoutReplacingBackups() async throws {
        let container = try PersistenceContainer.make(inMemory: true)
        let store = SwiftDataStore.make(container: container)
        let session = StrengthSession(name: "Legs", startedAt: now)
        let exercise = Exercise(name: "Custom", primaryMuscles: [], isCustom: true)
        let routine = Routine(name: "Push", exerciseIDs: [exercise.id])
        try await store.save(session)
        try await store.save(exercise)
        try await store.save(routine)
        let destination = MemoryDestination()
        let service = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store,
            progression: store, routines: store, cycleLogs: store, destination: destination
        )
        _ = try await service.backUp(now: now)
        let original = await destination.latest()
        let context = ModelContext(container)
        let bad = Data("damaged".utf8)
        context.insert(SessionRecord(id: UUID(), startedAt: now, payload: bad))
        context.insert(ExerciseRecord(id: UUID(), payload: bad))
        context.insert(RoutineRecord(id: UUID(), payload: bad))
        try context.save()

        #expect(try await store.sessions(from: .distantPast, to: .distantFuture) == [session])
        #expect(try await store.allExercises().contains(exercise))
        #expect(try await store.allRoutines() == [routine])
        #expect(try await store.unreadableRecordCount() == 3)
        let exported = try BackupCodec.decode(await service.exportData(now: now))
        #expect(exported.sessions == [session])
        #expect(exported.exercises.contains(exercise))
        #expect(exported.routines == [routine])
        do {
            _ = try await service.backUp(now: now.addingTimeInterval(60))
            Issue.record("A partial backup must not replace the previous backup")
        } catch BackupError.unreadableRecords(let count) {
            #expect(count == 3)
        }
        #expect(await destination.latest() == original)
        let verify = ModelContext(container)
        #expect(try verify.fetchCount(FetchDescriptor<SessionRecord>()) == 2)
        #expect(try verify.fetchCount(FetchDescriptor<ExerciseRecord>()) == 2)
        #expect(try verify.fetchCount(FetchDescriptor<RoutineRecord>()) == 2)
    }
}
