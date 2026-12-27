import CryptoKit
import Domain
import Foundation

// MARK: - Service

/// Backs up and restores everything in the repositories (ADR-0004). Restores merge by id, so restoring twice,
/// or restoring over existing data, never duplicates anything.
public actor RepositoryBackupService: BackupService {
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository
    private let checkIns: any CheckInRepository
    private let profiles: any ProfileRepository
    private let progression: any ProgressionSettingsRepository
    private let routines: any RoutineRepository
    private let garmin: (any GarminBackupStore)?
    private let destination: any BackupDestination
    private let appVersion: String?
    // Workout and check-in saves bypass the Settings model and share this service.
    private var restoreProtection: RestoreProtection
    private var isRestoring = false
    private var restoreGeneration = 0

    /// Wide enough to cover every check-in ever stored.
    private static let allDays = CalendarDay(year: 1970, month: 1, day: 1)...CalendarDay(year: 9999, month: 12, day: 31)

    public init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        checkIns: any CheckInRepository,
        profiles: any ProfileRepository,
        progression: any ProgressionSettingsRepository,
        routines: any RoutineRepository,
        destination: any BackupDestination,
        appVersion: String? = nil,
        garmin: (any GarminBackupStore)? = nil
    ) {
        self.workouts = workouts
        self.exercises = exercises
        self.checkIns = checkIns
        self.profiles = profiles
        self.progression = progression
        self.routines = routines
        self.destination = destination
        self.restoreProtection = (destination as? FolderBackupDestination)?.restoreProtection ?? RestoreProtection()
        self.appVersion = appVersion
        self.garmin = garmin
    }

    public func isConfigured() async -> Bool {
        await destination.isConfigured()
    }

    public func folderName() async -> String? {
        await destination.folderName()
    }

    public func configure(folder: URL) async throws {
        try await destination.configure(folder: folder)
    }

    public func backUp(now: Date) async throws -> BackupSummary {
        guard !isRestoring else { throw BackupError.wouldOverwriteWithEmpty }
        let generation = restoreGeneration
        guard await destination.isConfigured() else { throw BackupError.notConfigured }
        let document = try await makeDocument(now: now)
        if let bytes = try await destination.latest() {
            guard !restoreProtection.contains(bytes) else { throw BackupError.wouldOverwriteWithEmpty }
            let existing = try BackupCodec.decode(bytes)
            let missingSessions = document.sessions.isEmpty && !existing.sessions.isEmpty
            let missingGarmin = document.garmin == nil && existing.summary.hasGarminData
            if missingSessions || missingGarmin || (existing.hasUserData && !document.hasUserData) {
                throw BackupError.wouldOverwriteWithEmpty
            }
        }
        // A restore may have started while the snapshot was being assembled.
        guard generation == restoreGeneration else { throw BackupError.wouldOverwriteWithEmpty }
        try await destination.write(try BackupCodec.encode(document), at: now)
        return document.summary
    }

    @discardableResult
    public func backUpIfConfigured(now: Date) async -> Bool {
        guard await destination.isConfigured() else { return false }
        return (try? await backUp(now: now)) != nil
    }

    public func exportData(now: Date) async throws -> Data {
        try BackupCodec.encode(try await makeDocument(now: now))
    }

    public func latestBackup() async throws -> BackupDocument? {
        guard let data = try await destination.latest() else { return nil }
        return try BackupCodec.decode(data)
    }

    public func previewBackup(in folder: URL) async throws -> BackupDocument? {
        guard let data = try await destination.latest(in: folder) else { return nil }
        return try BackupCodec.decode(data)
    }

    public func restore(from data: Data) async throws -> BackupSummary {
        guard !isRestoring else { throw BackupError.restoreInProgress }
        let document = try BackupCodec.decode(data)
        isRestoring = true
        restoreGeneration += 1
        defer { isRestoring = false }

        // Confirmations can re-encode a document. Protect the actual file before the first repository write.
        // An unrelated import must not lock or unlock the active folder.
        let active = try? await destination.latest()
        let source = active.flatMap { (try? BackupCodec.decode($0)) == document ? $0 : nil }
        let marker = restoreProtection.begin(source ?? data)
        try await merge(document)
        restoreProtection.finish(marker)
        return document.summary
    }

    private func merge(_ document: BackupDocument) async throws {
        if !document.hasRecords && document.profile != AthleteProfile() {
            let current = try await profiles.profile()
            if current != AthleteProfile() && current != document.profile { throw BackupError.profileConflict }
        }
        // Exercises first, so restored sessions never point to missing exercises.
        for exercise in document.exercises {
            try await exercises.save(exercise)
        }
        let onDevice = try await workouts.readableSessions()
        try await workouts.save(document.sessions.keepingRecommendationLogs(from: onDevice))
        for checkIn in document.checkIns {
            try await checkIns.save(checkIn)
        }
        for entry in document.progressionSettings {
            try await progression.save(entry.settings, for: entry.exerciseID)
        }
        for routine in document.routines {
            try await routines.save(routine)
        }
        // Keep a profile the user already set up on this device; otherwise take the backup's.
        let deviceProfile = try await profiles.profile()
        if deviceProfile == AthleteProfile() {
            try await profiles.save(document.profile)
        } else if let inherited = deviceProfile.inheritingRecommendationRecording(from: document.profile) {
            try await profiles.save(inherited)
        }
        if let backup = document.garmin {
            try await garmin?.restoreBackup(backup)
        }
    }

    public func hasUserData() async throws -> Bool {
        let sessions = try await workouts.sessions(from: .distantPast, to: .distantFuture)
        if !sessions.isEmpty { return true }
        if await garmin?.backupSnapshot().isEmpty == false { return true }
        if try await routines.allRoutines().isEmpty == false { return true }
        if try await checkIns.checkIns(in: Self.allDays).isEmpty == false { return true }
        if try await progression.allProgressionSettings().isEmpty == false { return true }
        if try await profiles.profile() != AthleteProfile() { return true }
        let catalog = try await exercises.allExercises()
        return !BackupCodec.exportableExercises(all: catalog).isEmpty
    }

    private func makeDocument(now: Date) async throws -> BackupDocument {
        let snapshot = await garmin?.backupSnapshot()
        return BackupDocument(
            createdAt: now,
            appVersion: appVersion,
            sessions: try await workouts.sessions(from: .distantPast, to: .distantFuture),
            exercises: BackupCodec.exportableExercises(all: try await exercises.allExercises()),
            checkIns: try await checkIns.checkIns(in: Self.allDays),
            profile: try await profiles.profile(),
            progressionSettings: try await progression.allProgressionSettings()
                .map { ProgressionSettingsEntry(exerciseID: $0.key, settings: $0.value) }
                .sorted { $0.exerciseID.uuidString < $1.exerciseID.uuidString },
            routines: try await routines.allRoutines(),
            garmin: snapshot?.isEmpty == false ? snapshot : nil
        )
    }
}

/// Only fingerprints of unfinished restores are kept alongside the bookmark. Other destinations use memory.
private struct RestoreProtection: Sendable {
    private let suite: String?
    private let key: String?
    private var memory = Set<Data>()

    init(suite: String? = nil, key: String? = nil) {
        self.suite = suite
        self.key = key
    }

    private var defaults: UserDefaults {
        suite.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private var markers: Set<Data> {
        get {
            guard let key else { return memory }
            return Set(defaults.array(forKey: key) as? [Data] ?? [])
        }
        set {
            guard let key else {
                memory = newValue
                return
            }
            if newValue.isEmpty {
                defaults.removeObject(forKey: key)
            } else {
                defaults.set(Array(newValue), forKey: key)
            }
        }
    }

    func contains(_ bytes: Data) -> Bool {
        let pending = markers
        return !pending.isEmpty && pending.contains(Data(SHA256.hash(data: bytes)))
    }

    mutating func begin(_ bytes: Data) -> Data {
        let marker = Data(SHA256.hash(data: bytes))
        markers.insert(marker)
        return marker
    }

    mutating func finish(_ marker: Data) {
        markers.remove(marker)
    }
}

// MARK: - Folder destination

/// Writes backups into a folder the user picked (an iCloud Drive folder in the prototype), remembered with a
/// bookmark so it survives app restarts. Keeps `Overreach-backup.json` plus dated copies of the last days.
public actor FolderBackupDestination: BackupDestination {
    fileprivate nonisolated var restoreProtection: RestoreProtection {
        RestoreProtection(suite: defaultsSuite, key: bookmarkKey + ".unfinishedRestores")
    }

    private let defaultsSuite: String?
    private let bookmarkKey: String
    private let datedCopiesToKeep: Int
    private let calendar: Calendar

    public init(
        defaultsSuite: String? = nil,
        bookmarkKey: String = "backupFolderBookmark",
        datedCopiesToKeep: Int = 14,
        calendar: Calendar = .current
    ) {
        self.defaultsSuite = defaultsSuite
        self.bookmarkKey = bookmarkKey
        self.datedCopiesToKeep = datedCopiesToKeep
        self.calendar = calendar
    }

    /// The bookmark lives in UserDefaults (the standard one, or a named suite for tests).
    private var defaults: UserDefaults {
        defaultsSuite.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    public func isConfigured() -> Bool {
        defaults.data(forKey: bookmarkKey) != nil
    }

    public func folderName() -> String? {
        try? resolveFolder().lastPathComponent
    }

    public func configure(folder: URL) throws {
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        let bookmark = try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(bookmark, forKey: bookmarkKey)
    }

    public func write(_ data: Data, at date: Date) throws {
        let folder = try resolveFolder()
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }

        try data.write(to: folder.appendingPathComponent(BackupCodec.fileName), options: .atomic)
        try data.write(
            to: folder.appendingPathComponent(BackupCodec.datedFileName(for: date, calendar: calendar)), options: .atomic
        )
        try pruneDatedCopies(in: folder)
    }

    public func latest() throws -> Data? {
        guard isConfigured() else { return nil }
        return try latest(in: resolveFolder())
    }

    public func latest(in folder: URL) throws -> Data? {
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        let file = folder.appendingPathComponent(BackupCodec.fileName)
        do {
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    private func resolveFolder() throws -> URL {
        guard let bookmark = defaults.data(forKey: bookmarkKey) else { throw BackupError.notConfigured }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale)
        else { throw BackupError.folderUnavailable }
        if isStale, let refreshed = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(refreshed, forKey: bookmarkKey)
        }
        return url
    }

    /// Dated copies sort by name (ISO dates), so the oldest go first.
    private func pruneDatedCopies(in folder: URL) throws {
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasPrefix("Overreach-backup-") && $0.hasSuffix(".json") }
            .sorted()
        for name in names.dropLast(datedCopiesToKeep) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}
