import Foundation

/// Progression settings of one exercise, as stored in a backup.
public struct ProgressionSettingsEntry: Hashable, Codable, Sendable {
    public var exerciseID: UUID
    public var settings: ProgressionSettings

    public init(exerciseID: UUID, settings: ProgressionSettings) {
        self.exerciseID = exerciseID
        self.settings = settings
    }
}

/// Everything the user created, in one versioned JSON document (ADR-0004). Also the export format.
///
/// Built-in catalog exercises are not included unless the user changed them; they are part of the app.
public struct BackupDocument: Hashable, Codable, Sendable {
    /// Bump when the format changes in a way older apps cannot read.
    public static let currentFormatVersion = 11

    public var formatVersion: Int
    public var createdAt: Date
    public var appVersion: String?
    public var sessions: [StrengthSession]
    public var exercises: [Exercise]
    public var checkIns: [CheckIn]
    public var profile: AthleteProfile
    public var progressionSettings: [ProgressionSettingsEntry]
    public var routines: [Routine]
    public var garmin: GarminBackup?

    public init(
        formatVersion: Int = BackupDocument.currentFormatVersion,
        createdAt: Date,
        appVersion: String? = nil,
        sessions: [StrengthSession] = [],
        exercises: [Exercise] = [],
        checkIns: [CheckIn] = [],
        profile: AthleteProfile = AthleteProfile(),
        progressionSettings: [ProgressionSettingsEntry] = [],
        routines: [Routine] = [],
        garmin: GarminBackup? = nil
    ) {
        self.formatVersion = formatVersion
        self.createdAt = createdAt
        self.appVersion = appVersion
        self.sessions = sessions
        self.exercises = exercises
        self.checkIns = checkIns
        self.profile = profile
        self.progressionSettings = progressionSettings
        self.routines = routines
        self.garmin = garmin
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion, createdAt, appVersion, sessions, exercises, checkIns, profile, progressionSettings
        case routines, garmin
    }

    /// Tolerant decoding: sections added in later versions fall back to empty, so old backups keep loading.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            formatVersion: try container.decode(Int.self, forKey: .formatVersion),
            createdAt: try container.decode(Date.self, forKey: .createdAt),
            appVersion: try container.decodeIfPresent(String.self, forKey: .appVersion),
            sessions: try container.decodeIfPresent([StrengthSession].self, forKey: .sessions) ?? [],
            exercises: try container.decodeIfPresent([Exercise].self, forKey: .exercises) ?? [],
            checkIns: try container.decodeIfPresent([CheckIn].self, forKey: .checkIns) ?? [],
            profile: try container.decodeIfPresent(AthleteProfile.self, forKey: .profile) ?? AthleteProfile(),
            progressionSettings: try container.decodeIfPresent(
                [ProgressionSettingsEntry].self, forKey: .progressionSettings
            ) ?? [],
            routines: try container.decodeIfPresent([Routine].self, forKey: .routines) ?? [],
            garmin: try container.decodeIfPresent(GarminBackup.self, forKey: .garmin)
        )
    }

    /// A backup can contain personal data before the first workout is recorded.
    public var hasUserData: Bool {
        hasRecords || profile != AthleteProfile()
    }

    public var hasRecords: Bool {
        !sessions.isEmpty || garmin?.isEmpty == false || !routines.isEmpty || !exercises.isEmpty
            || !checkIns.isEmpty || !progressionSettings.isEmpty
    }

    public var summary: BackupSummary {
        BackupSummary(
            createdAt: createdAt,
            sessions: sessions.count,
            exercises: exercises.count,
            checkIns: checkIns.count,
            progressionSettings: progressionSettings.count,
            garminActivities: garmin?.activityCount ?? 0,
            garminMetricDays: garmin?.metrics.count ?? 0
        )
    }
}

public struct BackupSummary: Hashable, Sendable {
    public var createdAt: Date
    public var sessions: Int
    public var exercises: Int
    public var checkIns: Int
    public var progressionSettings: Int
    public var garminActivities: Int
    public var garminMetricDays: Int

    public var hasGarminData: Bool { garminActivities > 0 || garminMetricDays > 0 }

    public init(
        createdAt: Date, sessions: Int, exercises: Int, checkIns: Int, progressionSettings: Int,
        garminActivities: Int = 0, garminMetricDays: Int = 0
    ) {
        self.createdAt = createdAt
        self.sessions = sessions
        self.exercises = exercises
        self.checkIns = checkIns
        self.progressionSettings = progressionSettings
        self.garminActivities = garminActivities
        self.garminMetricDays = garminMetricDays
    }
}

public enum BackupError: Error, Equatable, Sendable {
    /// The file is not an Overreach backup.
    case notABackup
    /// The backup was written by a newer app version with a format this version cannot read.
    case newerFormat(Int)
    /// No backup folder has been chosen yet.
    case notConfigured
    /// The chosen folder can no longer be accessed (moved, deleted or permission lost).
    case folderUnavailable
    /// The folder holds data absent from this device, typically after a reinstall.
    case wouldOverwriteWithEmpty
    /// A profile-only restore cannot replace a different profile already on the device.
    case profileConflict
    /// One restore must finish before the next can merge into the same repositories.
    case restoreInProgress
}

/// Encoding, decoding and selection rules for backups. Pure, so it is tested on Linux.
public enum BackupCodec {
    public static let fileName = "Overreach-backup.json"

    public static func encode(_ document: BackupDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document)
    }

    public static func decode(_ data: Data) throws -> BackupDocument {
        struct Header: Decodable { var formatVersion: Int }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data) else { throw BackupError.notABackup }
        guard header.formatVersion <= BackupDocument.currentFormatVersion else {
            throw BackupError.newerFormat(header.formatVersion)
        }
        do {
            return try decoder.decode(BackupDocument.self, from: try migrate(data, from: header.formatVersion))
        } catch {
            throw BackupError.notABackup
        }
    }

    /// Brings an older backup up to the current format, one version at a time (ADR-0018).
    /// Version 2 adds detailed muscle labels. Decoding preserves the old broad labels and
    /// fills in unchanged built-in mappings from the catalog.
    /// Version 3 can record equipment-adjusted targets. Older entries decode without them.
    /// Version 4 adds optional routine variants to planned weeks. Older weeks inherit the base routine.
    /// Version 5 can carry a strength maintenance overlay. Older profiles have no overlay.
    /// Version 6 adds optional deload follow-up eligibility/answers. Older records remain ineligible.
    /// Version 7 adds explicit routine/session pairs; absent fields remain serial.
    /// Version 8 preserves explicit unlinks for nearby planned run matching.
    /// Version 9 can preserve cycling and swimming from Garmin.
    /// Version 10 remembers early lift dates and explicit reversals. Older assignments have neither.
    /// Version 11 keeps next-set recommendation logs with workouts. Older sessions have none (ADR-0073).
    static func migrate(_ data: Data, from version: Int) throws -> Data {
        guard version >= 1 else { throw BackupError.notABackup }
        var current = data
        var step = version
        while step < BackupDocument.currentFormatVersion {
            switch step {
            case 1, 2, 3, 4, 5, 6, 7, 8, 9, 10:
                guard var object = try JSONSerialization.jsonObject(with: current) as? [String: Any] else {
                    throw BackupError.notABackup
                }
                object["formatVersion"] = step + 1
                current = try JSONSerialization.data(withJSONObject: object)
            default: throw BackupError.notABackup  // every older version needs a step
            }
            step += 1
        }
        return current
    }

    /// Exercises worth backing up: custom ones and built-in ones the user changed.
    public static func exportableExercises(all: [Exercise], builtIn: [Exercise] = ExerciseCatalog.builtIn) -> [Exercise] {
        let original = Dictionary(builtIn.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return all.filter { original[$0.id] != $0 }
    }

    /// Dated file name for the rolling history, e.g. `Overreach-backup-2026-11-16.json`.
    public static func datedFileName(for date: Date, calendar: Calendar = .current) -> String {
        "Overreach-backup-\(CalendarDay(date, calendar: calendar)).json"
    }
}

/// Where backups are written (an iCloud Drive folder chosen by the user in the prototype).
public protocol BackupDestination: Sendable {
    func isConfigured() async -> Bool
    /// Display name of the chosen folder.
    func folderName() async -> String?
    func configure(folder: URL) async throws
    /// Writes `data` as the latest backup and as a dated copy, keeping a limited history.
    func write(_ data: Data, at date: Date) async throws
    /// The latest backup, if any.
    func latest() async throws -> Data?
    /// Read a candidate folder without enabling automatic writes to it.
    func latest(in folder: URL) async throws -> Data?
}

/// Backs up and restores everything the user created. Implemented in `Persistence`.
public protocol BackupService: Sendable {
    /// Only a manual export is safe when the app could not open its persistent store.
    var isExportOnly: Bool { get }
    func isConfigured() async -> Bool
    func folderName() async -> String?
    func configure(folder: URL) async throws
    /// Writes a backup to the destination and returns what it contains.
    func backUp(now: Date) async throws -> BackupSummary
    /// Same as `backUp`, but silently does nothing when no folder is configured. Returns `true` on success.
    @discardableResult
    func backUpIfConfigured(now: Date) async -> Bool
    /// The backup document as data, for sharing/exporting.
    func exportData(now: Date) async throws -> Data
    /// The latest backup at the destination, if any.
    func latestBackup() async throws -> BackupDocument?
    /// Inspect a folder before making it the active backup destination.
    func previewBackup(in folder: URL) async throws -> BackupDocument?
    /// Merges a backup into the store by id: nothing is duplicated, existing items are replaced by the backup's.
    func restore(from data: Data) async throws -> BackupSummary
    /// Whether the store has any user data (used to offer a restore on a fresh install).
    func hasUserData() async throws -> Bool
}

extension BackupService {
    public var isExportOnly: Bool { false }

    /// Services without folder browsing must never treat an unknown folder as empty.
    public func previewBackup(in folder: URL) async throws -> BackupDocument? {
        throw BackupError.folderUnavailable
    }
}
