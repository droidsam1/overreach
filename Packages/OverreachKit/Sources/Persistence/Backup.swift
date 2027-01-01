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
    private let cycleLogs: any CycleLogRepository
    private let garmin: (any GarminBackupStore)?
    private let destination: any BackupDestination
    private let diagnostics: any DiagnosticSink
    private let appVersion: String?

    /// Wide enough to cover every check-in and cycle log ever stored.
    private static let allDays = CalendarDay(year: 1970, month: 1, day: 1)...CalendarDay(year: 9999, month: 12, day: 31)

    public init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        checkIns: any CheckInRepository,
        profiles: any ProfileRepository,
        progression: any ProgressionSettingsRepository,
        routines: any RoutineRepository,
        cycleLogs: any CycleLogRepository,
        destination: any BackupDestination,
        appVersion: String? = nil,
        garmin: (any GarminBackupStore)? = nil,
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()
    ) {
        self.workouts = workouts
        self.exercises = exercises
        self.checkIns = checkIns
        self.profiles = profiles
        self.progression = progression
        self.routines = routines
        self.cycleLogs = cycleLogs
        self.destination = destination
        self.appVersion = appVersion
        self.garmin = garmin
        self.diagnostics = diagnostics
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
        try await backUp(now: now, attemptID: UUID())
    }

    public func backUp(now: Date, attemptID: UUID) async throws -> BackupSummary {
        let attempt = DiagnosticAttempt(.backupWrite, sink: diagnostics, id: attemptID)
        do {
            let summary = try await writeBackup(now: now)
            await attempt.finish(.succeeded)
            return summary
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            throw error
        }
    }

    private func writeBackup(now: Date) async throws -> BackupSummary {
        guard await destination.isConfigured() else { throw BackupError.notConfigured }
        let skipped = try await unreadableRecordCount()
        guard skipped == 0 else { throw BackupError.unreadableRecords(skipped) }
        let document = try await makeDocument(now: now)
        if let existing = try? await latestBackup() {
            let missingSessions = document.sessions.isEmpty && !existing.sessions.isEmpty
            let missingGarmin = document.garmin == nil && existing.summary.hasGarminData
            if missingSessions || missingGarmin { throw BackupError.wouldOverwriteWithEmpty }
        }
        try await destination.write(try BackupCodec.encode(document), at: now)
        return document.summary
    }

    @discardableResult
    public func backUpIfConfigured(now: Date) async -> Bool {
        guard await destination.isConfigured() else { return false }
        return (try? await backUp(now: now)) != nil
    }

    public func unreadableRecordCount() async throws -> Int {
        guard let reporting = workouts as? any UnreadableRecordReporting else { return 0 }
        return try await reporting.unreadableRecordCount()
    }

    public func exportData(now: Date) async throws -> Data {
        try BackupCodec.encode(try await makeDocument(now: now))
    }

    public func latestBackup() async throws -> BackupDocument? {
        guard let data = try await destination.latest() else { return nil }
        return try BackupCodec.decode(data)
    }

    public func restore(from data: Data) async throws -> BackupSummary {
        try await restore(from: data, attemptID: UUID())
    }

    public func restore(from data: Data, attemptID: UUID) async throws -> BackupSummary {
        let attempt = DiagnosticAttempt(.backupRestoreWrite, sink: diagnostics, id: attemptID)
        var written = 0
        var decoded = false
        do {
            let document = try BackupCodec.decode(data)
            decoded = true
            // Restore merges incrementally. Earlier writes remain if a later write fails.
            // Exercises first, so restored sessions never point to missing exercises.
            for exercise in document.exercises {
                try await exercises.save(exercise)
                written += 1
            }
            let onDevice = try await workouts.readableSessions()
            try await restoreSessions(
                document.sessions.keepingRecommendationLogs(from: onDevice), previous: onDevice, written: &written
            )
            for checkIn in document.checkIns {
                try await checkIns.save(checkIn)
                written += 1
            }
            for entry in document.progressionSettings {
                try await progression.save(entry.settings, for: entry.exerciseID)
                written += 1
            }
            for routine in document.routines {
                try await routines.save(routine)
                written += 1
            }
            // Saves the file's days and never deletes others.
            for log in document.cycleLogs ?? [] {
                try await cycleLogs.save(log)
                written += 1
            }
            if try await restoreProfile(from: document.profile) { written += 1 }
            if let backup = document.garmin {
                try await garmin?.restoreBackup(backup)
                if garmin != nil { written += 1 }
            }
            await attempt.finish(.succeeded)
            return document.summary
        } catch {
            let failure: DiagnosticOutcome = error is CancellationError ? .cancelled :
                .failed(reason: decoded ? .persistence : .decoding)
            let outcome: DiagnosticOutcome = written > 0 ? .partial : failure
            await attempt.finish(outcome)
            if written > 0 { throw BackupRestoreFailure.partial }
            throw error
        }
    }

    private func restoreSessions(
        _ sessions: [StrengthSession], previous: [StrengthSession], written: inout Int
    ) async throws {
        do {
            try await workouts.save(sessions)
            written += sessions.count
        } catch {
            // A repository may implement the batch as individual saves. Check for confirmed changes.
            if let current = try? await workouts.readableSessions() {
                let saved = Set(current)
                let before = Set(previous)
                if sessions.contains(where: { saved.contains($0) && !before.contains($0) }) { written += 1 }
            } else {
                // The store cannot establish whether the failed batch wrote anything.
                throw BackupRestoreFailure.uncertain
            }
            throw error
        }
    }

    private func restoreProfile(from profile: AthleteProfile) async throws -> Bool {
        let deviceProfile = try await profiles.profile()
        if deviceProfile == AthleteProfile() {
            try await profiles.save(profile)
        } else if let inherited = deviceProfile.inheritingRecommendationRecording(from: profile) {
            try await profiles.save(inherited)
        } else {
            return false
        }
        return true
    }

    public func hasUserData() async throws -> Bool {
        let sessions = try await workouts.sessions(from: .distantPast, to: .distantFuture)
        if !sessions.isEmpty { return true }
        return await garmin?.backupSnapshot().isEmpty == false
    }

    private func makeDocument(now: Date) async throws -> BackupDocument {
        let snapshot = await garmin?.backupSnapshot()
        let logs = try await cycleLogs.cycleLogs(in: Self.allDays)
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
            garmin: snapshot?.isEmpty == false ? snapshot : nil,
            cycleLogs: logs.isEmpty ? nil : logs
        )
    }
}

// MARK: - Folder destination

/// Writes backups into a folder the user picked (an iCloud Drive folder in the prototype), remembered with a
/// bookmark so it survives app restarts. Keeps `Overreach-backup.json` plus dated copies of the last days.
public actor FolderBackupDestination: BackupDestination {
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
        let folder = try resolveFolder()
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        let file = folder.appendingPathComponent(BackupCodec.fileName)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try Data(contentsOf: file)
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
