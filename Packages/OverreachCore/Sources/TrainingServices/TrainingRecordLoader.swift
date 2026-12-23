import Analytics
import Domain
import Foundation

/// Whether today's check-in is authoritative. Missing voluntary input is distinct from an unreadable source.
public enum CheckInAvailability: Hashable, Sendable {
    case unconfigured
    case available
    case unavailable
}

/// Reads the inputs shared by Today and the context export. The export can extend the windows for its own rows.
public struct TrainingRecordLoader: Sendable {
    public static let historyDays = DeloadDetection.historyDays
    public static let cycleDays = 366

    private let sources: SourceReader
    private let activity: [any ActivitySource]
    private let checkIns: (any CheckInRepository)?
    private let workouts: (any WorkoutRepository)?
    private let exercises: (any ExerciseRepository)?
    private let recordedStrength: (any RecordedStrengthSource)?
    private let routines: (any RoutineRepository)?
    private let progression: (any ProgressionSettingsRepository)?
    private let cycle: (any CycleSource)?

    public init(
        sources: [any MetricsSource], activity: [any ActivitySource], checkIns: (any CheckInRepository)?,
        workouts: (any WorkoutRepository)?, exercises: (any ExerciseRepository)?,
        recordedStrength: (any RecordedStrengthSource)?, routines: (any RoutineRepository)?,
        progression: (any ProgressionSettingsRepository)?, cycle: (any CycleSource)?
    ) {
        self.sources = SourceReader(sources: sources)
        self.activity = activity
        self.checkIns = checkIns
        self.workouts = workouts
        self.exercises = exercises
        self.recordedStrength = recordedStrength
        self.routines = routines
        self.progression = progression
        self.cycle = cycle
    }

    public struct Snapshot: Sendable {
        public let record: TrainingRecord
        public let walkOriginals: [WalkBout]
        public let runOriginals: [RunActivity]
        public let strengthOriginals: [RecordedStrengthActivity]
        public let metrics: SourceReading<[DailyMetrics]>
        public let metricsBySource: [DailyMetrics]
        public let allSessions: [StrengthSession]
        public let allCheckIns: [CheckIn]
        public let checkIn: CheckIn?
        public let checkInHistoryFailed: Bool
        public let sessionsConfigured: Bool
        public let currentCheckInAvailability: CheckInAvailability
