import Domain
import Foundation
import Persistence
import SettingsPresentation
import Testing

private actor MemoryDestination: BackupDestination {
    private var latestData: Data?
    private let candidateData: Data?
    private var configured: Bool

    init(configured: Bool = true, candidateData: Data? = nil) {
        self.configured = configured
        self.candidateData = candidateData
    }

    func isConfigured() -> Bool { configured }
    func folderName() -> String? { "Memory" }
    func configure(folder: URL) { configured = true }
    func latest(in folder: URL) -> Data? { candidateData ?? latestData }
    func write(_ data: Data, at date: Date) { latestData = data }
    func latest() -> Data? { latestData }
}

private actor FailFirstRoutineSave: RoutineRepository {
    private var shouldFail = true
    private var saved: [Routine] = []

    func allRoutines() -> [Routine] { saved }
    func deleteRoutine(id: UUID) { saved.removeAll { $0.id == id } }
    func save(_ routine: Routine) throws {
        if shouldFail {
            shouldFail = false
            throw CocoaError(.fileWriteOutOfSpace)
        }
        saved.append(routine)
    }
}

private func service(_ store: InMemoryStore, _ destination: MemoryDestination) -> RepositoryBackupService {
    RepositoryBackupService(
        workouts: store, exercises: store, checkIns: store, profiles: store, progression: store, routines: store,
        destination: destination
    )
}

@MainActor
@Suite("BackupModel")
struct BackupModelTests {
    @Test func temporaryStorageAllowsOnlyExplicitExport() async throws {
        let destination = MemoryDestination()
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let original = BackupDocument(createdAt: date, routines: [Routine(name: "Saved", kind: .mobility)])
        let bytes = try BackupCodec.encode(original)
        await destination.write(bytes, at: date)
        let store = InMemoryStore()
        let session = StrengthSession(name: "Temporary session", startedAt: date)
        await store.save(session)
        let backup = UnavailableStorageBackupService(exportService: service(store, destination))
        let model = BackupModel(service: backup)

        await model.load()
        #expect(model.isExportOnly)
        #expect(model.backupWarning?.contains("temporary") == true)
        #expect(!model.isConfigured)
        #expect(await backup.backUpIfConfigured(now: date) == false)
        await #expect(throws: BackupError.folderUnavailable) { try await backup.backUp(now: date) }
        await #expect(throws: BackupError.folderUnavailable) { try await backup.restore(from: bytes) }
        #expect(await store.allRoutines().isEmpty)
        #expect(await destination.latest() == bytes)
        let exported = try await backup.exportData(now: date)
        #expect(try BackupCodec.decode(exported).sessions == [session])
    }

    @Test(arguments: [false, true])
    func changedSourceRequiresNewConfirmation(atLaunch: Bool) async throws {
        let destination = MemoryDestination()
        let store = InMemoryStore()
        let model = BackupModel(service: service(store, destination))
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let first = Routine(name: "Morning", kind: .mobility)
        let replacement = Routine(name: "Evening", kind: .mobility)
        let original = BackupDocument(createdAt: date, routines: [first])
        let changed = BackupDocument(createdAt: date, routines: [replacement])
        await destination.write(try BackupCodec.encode(original), at: date)
        if atLaunch {
            await model.checkRestoreOffer()
        } else {
            await model.chooseFolder(FileManager.default.temporaryDirectory, forRestore: true)
        }
        #expect(model.isOfferingRestore)
        model.isOfferingRestore = false
        // The displayed date and session count are identical, but the contents changed.
        await destination.write(try BackupCodec.encode(changed), at: date)
        await model.acceptRestoreOffer()
        #expect(await store.allRoutines().isEmpty)
        #expect(model.isOfferingRestore)
        model.isOfferingRestore = false
        await model.acceptRestoreOffer()
        #expect(await store.allRoutines() == [replacement])
        #expect(!model.isOfferingRestore)
    }

    @Test func fileConfirmationSurvivesDialogDismissalAndHonorsCancellation() async throws {
        let store = InMemoryStore()
        let model = BackupModel(service: service(store, MemoryDestination()))
        let routine = Routine(name: "Mobility", kind: .mobility)
        let data = try BackupCodec.encode(BackupDocument(createdAt: .now, routines: [routine]))

        model.prepareRestore(fileData: data)
        model.cancelRestore()
        await model.confirmRestore()
        #expect(await store.allRoutines().isEmpty)

        model.prepareRestore(fileData: data)
        model.isConfirmingRestore = false
        model.prepareRestore(fileData: Data())
        await model.confirmRestore()
        #expect(await store.allRoutines().isEmpty)

        model.prepareRestore(fileData: data)
        #expect(model.isConfirmingRestore)
        model.isConfirmingRestore = false
        await model.confirmRestore()
        #expect(await store.allRoutines() == [routine])
        #expect(model.pendingRestore == nil)
    }

    @Test func freshInstallIsOfferedTheLatestBackup() async throws {
        let destination = MemoryDestination()
        let original = InMemoryStore()
        await original.save(StrengthSession(name: "Push", startedAt: Date(timeIntervalSince1970: 1_790_000_000)))
        _ = try await service(original, destination).backUp(now: Date(timeIntervalSince1970: 1_790_100_000))

        let fresh = InMemoryStore()
        let model = BackupModel(service: service(fresh, destination))
        await model.checkRestoreOffer()
        #expect(model.restoreOffer?.sessions == 1)

        await model.acceptRestoreOffer()
        #expect(model.restoreOffer == nil)
        #expect(try await fresh.sessions(from: .distantPast, to: .distantFuture).count == 1)
    }

    @Test func noOfferWhenTheDeviceAlreadyHasData() async throws {
        let destination = MemoryDestination()
        let store = InMemoryStore()
        await store.save(StrengthSession(name: "Legs", startedAt: Date(timeIntervalSince1970: 1_790_000_000)))
        _ = try await service(store, destination).backUp(now: .now)

        let model = BackupModel(service: service(store, destination))
        await model.checkRestoreOffer()
        #expect(model.restoreOffer == nil)
    }

    @Test func routineOnlyBackupSurvivesFolderSelectionAndBackgrounding() async throws {
        let destination = MemoryDestination(configured: false)
        let routine = Routine(name: "Mobility", exerciseIDs: [], kind: .mobility)
        let original = BackupDocument(createdAt: Date(timeIntervalSince1970: 1_790_000_000), routines: [routine])
        let bytes = try BackupCodec.encode(original)
        await destination.write(bytes, at: original.createdAt)
        let fresh = InMemoryStore()
        let model = BackupModel(service: service(fresh, destination))

        await model.chooseFolder(FileManager.default.temporaryDirectory)
        #expect(model.restoreOffer == original.summary)
        #expect(model.restoreOfferMessage?.hasPrefix("A backup from ") == true)
        await model.backUpIfConfigured()
        #expect(await destination.latest() == bytes)

        // SwiftUI dismisses the alert before the Restore button's task resumes.
        model.isOfferingRestore = false
        await model.acceptRestoreOffer()
        #expect(await destination.isConfigured())
        #expect(await fresh.allRoutines() == [routine])
        #expect(model.message == "Backup restored.")
        await model.checkRestoreOffer()
        #expect(model.restoreOffer == nil)
    }

    @Test func onboardingAnswersDoNotSuppressAnExplicitRestore() async throws {
        let destination = MemoryDestination()
        let routine = Routine(name: "Mobility", kind: .mobility)
        let original = BackupDocument(createdAt: .now, routines: [routine])
        let bytes = try BackupCodec.encode(original)
        await destination.write(bytes, at: original.createdAt)
        let profile = AthleteProfile(goal: TrainingGoal(kind: .strength))
        let store = InMemoryStore(profile: profile)
        let model = BackupModel(service: service(store, destination))

        await model.chooseFolder(FileManager.default.temporaryDirectory, forRestore: true)
        #expect(model.restoreOffer == original.summary)
        await model.backUpIfConfigured()
        #expect(await destination.latest() == bytes)
        await model.acceptRestoreOffer()
        #expect(await store.allRoutines() == [routine])
        #expect(await store.profile() == profile)
    }

    @Test func rejectsFilesThatAreNotBackups() {
        let model = BackupModel(service: service(InMemoryStore(), MemoryDestination()))
        model.prepareRestore(fileData: Data("Date,Exercise Name\n".utf8))
        #expect(model.pendingRestore == nil)
        #expect(model.message != nil)
    }

    @Test func choosingAnExistingFolderAfterSetupOffersRecoveryBeforeWriting() async throws {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let backups = [
            BackupDocument(createdAt: now, routines: [Routine(name: "Mobility", kind: .mobility)]),
            BackupDocument(createdAt: now, sessions: [StrengthSession(name: "Push", startedAt: now)]),
        ]
        for backup in backups {
            let destination = MemoryDestination(configured: false)
            let bytes = try BackupCodec.encode(backup)
            await destination.write(bytes, at: now)
            let store = InMemoryStore(profile: AthleteProfile(goal: TrainingGoal(kind: .strength)))
            let model = BackupModel(service: service(store, destination))
            await model.chooseFolder(FileManager.default.temporaryDirectory)
            #expect(model.restoreOffer == backup.summary)
            #expect(await destination.isConfigured() == false)
            #expect(await destination.latest() == bytes)
        }
    }

    @Test func conflictingProfileOnlyRestoreKeepsTheOriginalFile() async throws {
        let destination = MemoryDestination(configured: false)
        let backup = BackupDocument(createdAt: .now, profile: AthleteProfile(birthYear: 1985))
        let bytes = try BackupCodec.encode(backup)
        await destination.write(bytes, at: backup.createdAt)
        let profile = AthleteProfile(goal: TrainingGoal(kind: .strength))
        let store = InMemoryStore(profile: profile)
        let model = BackupModel(service: service(store, destination))
        await model.chooseFolder(FileManager.default.temporaryDirectory, forRestore: true)
        await model.acceptRestoreOffer()
        #expect(model.message?.contains("different profile") == true)
        await model.backUpIfConfigured()
        #expect(await store.profile() == profile)
        #expect(await destination.isConfigured() == false)
        #expect(await destination.latest() == bytes)
    }

    @Test func activeFolderConflictBlocksManualAndAutomaticWrites() async throws {
        let destination = MemoryDestination()
        let backup = BackupDocument(createdAt: .now, profile: AthleteProfile(birthYear: 1985))
        let bytes = try BackupCodec.encode(backup)
        await destination.write(bytes, at: backup.createdAt)
        let store = InMemoryStore(profile: AthleteProfile(goal: TrainingGoal(kind: .strength)))
        let backupService = service(store, destination)
        let model = BackupModel(service: backupService)
        await model.chooseFolder(FileManager.default.temporaryDirectory, forRestore: true)
        model.isOfferingRestore = false
        await model.acceptRestoreOffer()
        #expect(model.message?.contains("different profile") == true)
        await model.backUpNow()
        #expect(await destination.latest() == bytes)
        await model.backUpIfConfigured()
        #expect(await destination.latest() == bytes)
        // Check-ins and workout saves use the service directly, bypassing Settings.
        #expect(await backupService.backUpIfConfigured(now: .now) == false)
        #expect(await destination.latest() == bytes)
    }

    @Test func conflictInAnotherFolderDoesNotDisableActiveBackups() async throws {
        let candidate = BackupDocument(createdAt: .now, profile: AthleteProfile(birthYear: 1985))
        let bytes = try BackupCodec.encode(candidate)
        let destination = MemoryDestination(candidateData: bytes)
        let profile = AthleteProfile(goal: TrainingGoal(kind: .strength))
        let store = InMemoryStore(profile: profile)
        let backupService = service(store, destination)
        let model = BackupModel(service: backupService)
        let folder = FileManager.default.temporaryDirectory
        await model.chooseFolder(folder)
        model.isOfferingRestore = false
        await model.acceptRestoreOffer()
        #expect(model.message?.contains("different profile") == true)
        #expect(await backupService.backUpIfConfigured(now: .now))
        await model.backUpIfConfigured()
        #expect(try await backupService.latestBackup()?.profile == profile)
        #expect(await destination.latest(in: folder) == bytes)
    }

    @Test(arguments: [false, true])
    func failedRestoreProtectsTheFolderUntilRetrySucceeds(alreadyActive: Bool) async throws {
        let destination = MemoryDestination(configured: alreadyActive)
        let routine = Routine(name: "Mobility", kind: .mobility)
        let backup = BackupDocument(createdAt: .now, routines: [routine])
        let bytes = try BackupCodec.encode(backup)
        await destination.write(bytes, at: backup.createdAt)
        let store = InMemoryStore(profile: AthleteProfile(goal: TrainingGoal(kind: .strength)))
        let routines = FailFirstRoutineSave()
        let backupService = RepositoryBackupService(
            workouts: store, exercises: store, checkIns: store, profiles: store, progression: store,
            routines: routines, destination: destination
        )
        let model = BackupModel(service: backupService)
        let folder = FileManager.default.temporaryDirectory
        await model.chooseFolder(folder)
        await model.acceptRestoreOffer()
        await model.backUpIfConfigured()
        #expect(await backupService.backUpIfConfigured(now: .now) == false)
        #expect(await destination.isConfigured() == alreadyActive)
        #expect(await destination.latest() == bytes)
        if alreadyActive {
            model.prepareRestore(fileData: bytes)
            await model.confirmRestore()
        } else {
            await model.chooseFolder(folder)
            await model.acceptRestoreOffer()
        }
        #expect(await routines.allRoutines() == [routine])
        #expect(await destination.isConfigured())
        await model.backUpNow()
        #expect(model.lastBackup != nil)
        #expect(model.message == nil)
        #expect(await backupService.backUpIfConfigured(now: .now))
    }
}
