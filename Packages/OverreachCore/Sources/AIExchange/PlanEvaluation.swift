import Domain
import Foundation

/// A local, read-only view of the records relevant to the import. Supply the authoritative catalog and plan state.
public struct PlanEvaluationSnapshot: Sendable {
    public let today: CalendarDay
    public let calendar: Calendar
    public let exercises: [Exercise]
    public let routines: [Routine]
    public let settings: [UUID: ProgressionSettings]
    public let profile: AthleteProfile?
    /// Nil means the source was unavailable or withheld. An empty array represents a supplied empty history.
    public let runs: [RunActivity]?
    /// Optional device-local tracks keyed by run ID.
    public let runningTracks: [String: RunningTrack]
    /// Whether the supplied records cover the seven days before today.
    public let coversPreviousRunningWeek: Bool
    /// Optional maximum sessions during the seven days starting on the given day, keyed by block week start.
    public let availability: [CalendarDay: Availability]
    public let strengthSessions: [StrengthSession]

    public struct Availability: Codable, Hashable, Sendable {
        public let strengthSlots: Int
        public let runSlots: Int

        public init(strengthSlots: Int, runSlots: Int) {
            self.strengthSlots = max(0, strengthSlots)
            self.runSlots = max(0, runSlots)
        }
    }

    public init(
        today: CalendarDay, calendar: Calendar, exercises: [Exercise], routines: [Routine] = [],
        settings: [UUID: ProgressionSettings] = [:], profile: AthleteProfile? = nil, runs: [RunActivity]? = nil,
        availability: [CalendarDay: Availability] = [:], strengthSessions: [StrengthSession] = [],
        coversPreviousRunningWeek: Bool = true, runningTracks: [String: RunningTrack] = [:]
    ) {
        self.today = today
        self.calendar = calendar
        self.exercises = exercises
        self.routines = routines
        self.settings = settings
        self.profile = profile
        self.runs = runs
        self.runningTracks = runningTracks
        self.coversPreviousRunningWeek = runs != nil && coversPreviousRunningWeek
        self.availability = availability
        self.strengthSessions = strengthSessions
    }
}

/// Versioned dry-run result for the offline coaching workflow (ADR-0055).
public struct PlanEvaluation: Encodable, Sendable {
    public static let formatName = "overreach.plan-evaluation"
    public static let currentVersion = 2

    public let format = formatName
    public let version = currentVersion
    public let asOf: CalendarDay
    public let timeZone: String
    public let candidateVersion: Int?
    /// Whether the app could read this envelope and version. Import checks also need the local snapshot.
    public let readable: Bool
    public let canImport: Bool
    public let mode: String?
    public let errors: [Diagnostic]
    public let warnings: [Diagnostic]
    public let current: Projection
    /// Absent when the import would be rejected.
    public let proposed: Projection?
    public let changes: Changes?
    public let actualRunning: RunningHistory?
    /// The app-computed performance selected to set paces, absent when no time goal or usable mark exists.
    public let runningFitness: RunningFitness?

    public struct RunningFitness: Encodable, Sendable {
        public let day: CalendarDay
        public let source: String
        public let distanceMeters: Double
        public let seconds: Double
        public let paceRangeSecondsPerKm: PaceRange?
    }

    public struct PaceRange: Encodable, Sendable {
        public let fast: Double
        public let slow: Double
    }

    public struct Diagnostic: Codable, Hashable, Sendable {
        public let code: String
        public let path: String
        public let correction: String
        public let evidence: EvidenceReference?

        init(_ code: String, _ path: String, _ correction: String, evidence: EvidenceReference? = nil) {
            self.code = code
            self.path = path
            self.correction = correction
            self.evidence = evidence
        }
    }

    public struct Projection: Encodable, Sendable {
        public let goalKind: TrainingGoal.Kind?
        public let priority: DisciplinePriority?
        public let runningGoal: RunningGoal?
        public let blocks: [Block]
        /// Includes dated rest, optional, postponed and completed entries.
        public let runs: [PlannedRun]
        public let routineEstimates: [Session]
        public let runningWeeks: [PlannedRunWeek]
        public let datedStrength: [PlannedStrength]
    }

    public struct Block: Encodable, Sendable {
        public let id: String?
        public let name: String?
        public let start: CalendarDay
        public let focus: TrainingFocus
        public let minimum: Int
        public let target: Int
        public let maximum: Int
        public let weeks: [Week]
    }

    public struct Week: Encodable, Sendable {
        public let start: CalendarDay
        public let adjustment: TrainingBlock.WeekAdjustment?
        public let availability: PlanEvaluationSnapshot.Availability?
        public let scenarios: [Scenario]
        public let optionalRoutines: [Session]
        public let requiredRunning: RunDose
        public let optionalRunning: RunDose
    }

    public struct Scenario: Encodable, Sendable {
        public let requestedSessions: Int
        public let sessions: [Session]
        public let setsByMuscle: [MuscleSets]
    }

    public struct Session: Encodable, Sendable {
        public let routineID: UUID
        public let name: String
        public let estimatedSeconds: Double
        public let workingSets: Double
        public let averageTargetRPE: Double?
        public let missingExercises: Int
    }

    public struct MuscleSets: Encodable, Sendable {
        public let muscle: MuscleGroup
        public let direct: Double
        /// Direct sets plus half credit for secondary involvement, using effective-set rules.
        public let fractional: Double
    }

    public struct RunDose: Encodable, Sendable {
        public let count: Int
        public let knownDistanceMeters: Double
        public let knownDurationSeconds: Double
        public let distancesKnown: Int
        public let durationsKnown: Int
    }

    public struct RunningHistory: Encodable, Sendable {
        public let from: CalendarDay
        public let toExclusive: CalendarDay
        public let weeks: [ActualRunWeek]
        public let longestKnownContinuousMeters: Double?
        public let activitiesWithKnownContinuity: Int
        public let unmatchedActivities: Int
    }

    public struct PlannedRunWeek: Encodable, Sendable {
        public let start: CalendarDay
        public let required: RunDose
        public let optional: RunDose
        public let requiredDistanceRatioToObservedWeek: Double?
        public let requiredDurationRatioToObservedWeek: Double?
    }

    public struct ActualRunWeek: Encodable, Sendable {
        public let start: CalendarDay
        public let dose: RunDose
    }

    public struct Changes: Encodable, Sendable {
        public let blocks: [Change]
        public let runs: [Change]
        public let routines: [RoutineChange]
        public let progression: [ProgressionChange]
        public let completedRunsPreserved: Int
    }

    public struct Change: Encodable, Sendable {
        public let id: String?
        public let day: CalendarDay?
        public let action: PlanOutcome.Change
    }

    public struct RoutineChange: Encodable, Sendable {
        public let action: PlanOutcome.Change
        public let before: Routine?
        public let after: Routine
    }

    public struct ProgressionChange: Encodable, Sendable {
        public let exerciseID: UUID
        public let before: ProgressionSettings?
        public let after: ProgressionSettings
    }
}
