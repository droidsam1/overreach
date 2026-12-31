import Foundation

// Protocols implemented by data modules (Persistence, HealthKitSource, GarminSource) and injected into
// features by the App's composition root. Features only ever see these.

/// Counts unreadable records by kind without modifying the store.
public struct UnreadableRecords: Sendable {
    public var sessions: Int
    public var exercises: Int
    public var routines: Int

    public init(sessions: Int = 0, exercises: Int = 0, routines: Int = 0) {
        self.sessions = sessions
        self.exercises = exercises
        self.routines = routines
    }

    public var total: Int { sessions + exercises + routines }
}

public protocol UnreadableRecordReporting: Sendable {
    func unreadableRecords() async throws -> UnreadableRecords
}

extension UnreadableRecordReporting {
    public func unreadableRecordCount() async throws -> Int { try await unreadableRecords().total }
}

public protocol WorkoutRepository: Sendable {
    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession]
    func save(_ session: StrengthSession) async throws
    /// Saves many sessions in one go (import, restore), replacing sessions with the same id.
    func save(_ sessions: [StrengthSession]) async throws
    func deleteSession(id: UUID) async throws
    func containsSession(id: UUID) async throws -> Bool
    /// Every session that can be read. A store skips damaged ones, so that a restore can replace them.
    func readableSessions() async throws -> [StrengthSession]
}

public enum StoredHistoryError: Error {
    case incomplete
}

extension WorkoutRepository {
    /// Use for decisions that require complete history. Browsing can still use the readable sessions.
    public func completeSessions(from start: Date, to end: Date) async throws -> [StrengthSession] {
        if let reporting = self as? any UnreadableRecordReporting,
           try await reporting.unreadableRecords().sessions > 0 {
            throw StoredHistoryError.incomplete
        }
        return try await sessions(from: start, to: end)
    }

    public func readableSessions() async throws -> [StrengthSession] {
        try await sessions(from: .distantPast, to: .distantFuture)
    }

    public func containsSession(id: UUID) async throws -> Bool {
        try await sessions(from: .distantPast, to: .distantFuture).contains { $0.id == id }
    }

    /// Default: one save per session. Stores override it to write a batch at once.
    public func save(_ sessions: [StrengthSession]) async throws {
        for session in sessions {
            try await save(session)
        }
    }
}

/// One device-local workout draft. The feature owns the versioned payload.
@MainActor
public protocol WorkoutDraftStore: Sendable {
    func readDraft() throws -> Data?
    /// Replaces the draft atomically, or removes it when data is nil.
    func writeDraft(_ data: Data?) throws
}

public protocol ExerciseRepository: Sendable {
    func allExercises() async throws -> [Exercise]
    func save(_ exercise: Exercise) async throws
    /// Removes a user exercise (e.g. after merging it into another one). For a built-in exercise this only drops
    /// the user's edits; the built-in definition stays.
    func deleteExercise(id: UUID) async throws
}

public protocol RoutineRepository: Sendable {
    /// Every routine, sorted by name.
    func allRoutines() async throws -> [Routine]
    func save(_ routine: Routine) async throws
    func deleteRoutine(id: UUID) async throws
}

public protocol CheckInRepository: Sendable {
    func checkIn(for day: CalendarDay) async throws -> CheckIn?
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn]
    func save(_ checkIn: CheckIn) async throws
}

/// A source of recovery metrics and runs (Apple Health, Garmin Connect, …).
public protocol MetricsSource: Sendable {
    var kind: DataSourceKind { get }
    /// Whether the source can be used right now (permissions granted, signed in, …).
    func isAvailable() async -> Bool
    /// Asks the user for access (e.g. the Apple Health permission sheet). Does nothing when not needed.
    /// Throws when the request itself cannot be made (e.g. the app was signed without the HealthKit entitlement),
    /// not when the user declines.
    func requestAccess() async throws
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics]
    func runs(from start: Date, to end: Date) async throws -> [RunActivity]
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity]
}

extension MetricsSource {
    public func requestAccess() async {}
    public func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] { [] }
}

/// Strength workouts recorded outside the app, available to match with logged sessions.
public protocol RecordedStrengthSource: Sendable {
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity]
    /// The same recordings, saying whether some could not be read, so that absence can be told from failure.
    func readStrengthActivities(from start: Date, to end: Date) async -> RecordedStrengthReading
}

/// What could be read, and whether that is everything.
public struct RecordedStrengthReading: Sendable {
    public let activities: [RecordedStrengthActivity]
    public let failed: Bool

    public init(_ activities: [RecordedStrengthActivity], failed: Bool = false) {
        self.activities = activities
        self.failed = failed
    }
}

extension RecordedStrengthSource {
    public func readStrengthActivities(from start: Date, to end: Date) async -> RecordedStrengthReading {
        RecordedStrengthReading(await strengthActivities(from: start, to: end))
    }
}

public protocol ProfileRepository: Sendable {
    func profile() async throws -> AthleteProfile
    func save(_ profile: AthleteProfile) async throws
    /// Atomically changes the current profile in stores that can serve competing writers.
    func updateProfile(_ change: @Sendable (inout AthleteProfile) throws -> Void) async throws
}

extension ProfileRepository {
    public func updateProfile(_ change: @Sendable (inout AthleteProfile) throws -> Void) async throws {
        let current = try await profile()
        var updated = current
        try change(&updated)
        if updated != current { try await save(updated) }
    }
}

/// A source of menstrual cycle data (Apple Health, manual check-in entries). ADR-0009.
public protocol CycleSource: Sendable {
    /// Throws `CycleSourceUnavailable` when this install can never read it, any other error when a read failed.
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent]
    /// The events with whether they are the whole picture. Consumers of bleeding history read this one.
    func cycleReading(in range: ClosedRange<CalendarDay>) async throws -> CycleReading
}

extension CycleSource {
    public func cycleReading(in range: ClosedRange<CalendarDay>) async throws -> CycleReading {
        CycleReading(events: try await menstrualEvents(in: range))
    }
}

/// A source of everyday steps and walks (Apple Health, Garmin). ADR-0010.
public protocol ActivitySource: Sendable {
    func dailyActivity(in range: ClosedRange<CalendarDay>) async throws -> [DailyActivity]
}

/// Per-exercise progression configuration. `nil` means "use the default for the exercise".
public protocol ProgressionSettingsRepository: Sendable {
    func progressionSettings(for exerciseID: UUID) async throws -> ProgressionSettings?
    func save(_ settings: ProgressionSettings, for exerciseID: UUID) async throws
    /// Returns the exercise to its defaults.
    func deleteProgressionSettings(for exerciseID: UUID) async throws
    func allProgressionSettings() async throws -> [UUID: ProgressionSettings]
}

/// Whether this device already went through, or skipped, the first-run setup.
public protocol OnboardingStatusStore: Sendable {
    func isOnboardingCompleted() async -> Bool
    func markOnboardingCompleted() async
    /// The last app version whose "What's new" the user saw; `nil` if never.
    func lastSeenReleaseNotesVersion() async -> String?
    func markReleaseNotesSeen(version: String) async
}

/// One-off local notifications identified by a stable id: scheduling again with the same id replaces it.
public protocol LocalReminderScheduler: Sendable {
    /// Asks for permission the first time; does nothing if it is refused or `date` has passed.
    func schedule(id: String, at date: Date, title: String, body: String) async
    func cancel(id: String) async
}

/// Whether the app may show notifications.
public enum NotificationPermission: Sendable {
    case granted, denied, notAsked
}

/// A notification repeated every day at a time the user chose, identified by a stable id.
public protocol DailyReminderScheduler: Sendable {
    /// Asks for permission the first time; false when notifications are not allowed.
    func requestPermission() async -> Bool
    /// The current permission, without asking.
    func permission() async -> NotificationPermission
    /// Replaces the reminder with the same id. False when it could not be scheduled.
    func scheduleDaily(id: String, hour: Int, minute: Int, title: String, body: String) async -> Bool
    func cancelDaily(id: String) async
}

/// Alerts the user when a rest ends while the app is in the background. There is at most one pending alert.
public protocol RestAlertScheduler: Sendable {
    func scheduleRestEnd(at date: Date, title: String, body: String) async -> DiagnosticOutcome
    func cancelRestEnd() async
}

/// Keeps logged sessions in the user's health app (ADR-0016). Implementations ask for permission when needed and
/// do nothing if it is refused.
public protocol HealthWorkoutWriter: Sendable {
    /// Writes the workout of `session`, replacing any workout already written for it.
    func saveWorkout(for session: StrengthSession) async throws
    func deleteWorkout(forSessionID sessionID: UUID) async throws
    /// Strength workouts that other apps (e.g. Garmin Connect from a watch) wrote to the health app between `start`
    /// and `end`. Empty when they cannot be read.
    func strengthWorkoutsFromOtherSources(from start: Date, to end: Date) async throws -> [RecordedStrengthActivity]
}

extension HealthWorkoutWriter {
    /// Default for writers that cannot read other apps' workouts: nothing to compare with.
    public func strengthWorkoutsFromOtherSources(
        from start: Date, to end: Date
    ) async throws -> [RecordedStrengthActivity] {
        []
    }

    /// Brings the health app in line with `session`. Best effort: the session is already safe in the app.
    /// A session another app already recorded (the same workout from a watch) is not written twice (ADR-0023).
    public func sync(_ session: StrengthSession) async {
        if session.belongsInHealth, await recordedElsewhere([session]).isEmpty {
            try? await saveWorkout(for: session)
        } else {
            await removeWorkout(forSessionID: session.id)
        }
    }

    /// Removes this app's copy of sessions that another app recorded later, e.g. once Garmin Connect has synced the
    /// watch's workout. Runs at launch over recent sessions. Best effort.
    public func reconcile(_ sessions: [StrengthSession]) async {
        for sessionID in await recordedElsewhere(sessions.filter(\.belongsInHealth)) {
            await removeWorkout(forSessionID: sessionID)
        }
    }

    /// Ids of the sessions that match a strength workout written by another app (`StrengthActivityMatching`).
    private func recordedElsewhere(_ sessions: [StrengthSession]) async -> Set<UUID> {
        guard let start = sessions.map(\.startedAt).min(),
            let end = sessions.compactMap(\.endedAt).max()
        else { return [] }
        let margin: TimeInterval = 3_600
        let others = (try? await strengthWorkoutsFromOtherSources(
            from: start.addingTimeInterval(-margin), to: end.addingTimeInterval(margin)
        )) ?? []
        guard !others.isEmpty else { return [] }
        return Set(StrengthActivityMatching.match(sessions: sessions, activities: others).bySession.keys)
    }

    /// Removes the workout of a session, if there is one. Best effort.
    public func removeWorkout(forSessionID sessionID: UUID) async {
        try? await deleteWorkout(forSessionID: sessionID)
    }
}

/// What an import would add, shown to the user before anything is saved (ADR-0011).
public struct ImportPreview: Sendable {
    public var sessions: [StrengthSession]
    /// Exercises not in the catalog; created as custom exercises that still need a muscle mapping.
    public var newExercises: [Exercise]
    /// 1-based line numbers that could not be read.
    public var skippedLines: [Int]

    public init(sessions: [StrengthSession], newExercises: [Exercise], skippedLines: [Int]) {
        self.sessions = sessions
        self.newExercises = newExercises
        self.skippedLines = skippedLines
    }

    public var setCount: Int {
        sessions.reduce(0) { total, session in total + session.entries.reduce(0) { $0 + $1.sets.count } }
    }
}

/// Why a training history file could not be read.
public enum HistoryImportError: Error, Sendable, Equatable {
    case emptyFile
    case missingColumns([String])
}

/// Reads training history in the canonical CSV format (Strong's columns). Implemented in the App with
/// `StrongImport`, so features don't depend on the parser.
public protocol TrainingHistoryImporter: Sendable {
    func preview(csv: String, weightUnit: WeightUnit, catalog: [Exercise]) throws -> ImportPreview
}
