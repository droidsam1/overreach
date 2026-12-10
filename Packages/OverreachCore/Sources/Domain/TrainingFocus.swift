import Foundation

/// What a block, session or exercise is mainly trying to develop (ADR-0013, `docs/design/training-focus.md`).
public enum TrainingFocus: String, Codable, Sendable, CaseIterable {
    /// Maximal strength: heavy loads, low reps, long rests.
    case strength
    /// Muscle growth: moderate loads, close to failure, enough volume.
    case hypertrophy
    /// Both, in the same session or week (e.g. heavy top sets + back-off volume).
    case mixed
    /// Local muscular endurance: light loads, high reps, short rests.
    case endurance
}

/// Which discipline wins when a hybrid athlete's running and strength sessions compete for the same days.
public enum DisciplinePriority: String, Codable, Sendable, CaseIterable {
    case balanced
    case running
    case strength
}

/// The user's current training goal, which the balance analysis and the block advisor judge against.
public struct TrainingGoal: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// Get stronger on the priority lifts (1RM / few-rep strength).
        case strength
        /// Build muscle.
        case hypertrophy
        /// Strength and muscle with no single priority.
        case general
        /// Strength training supporting running (hybrid athlete).
        case hybrid
    }

    public var kind: Kind
    /// Optional date to peak for (e.g. a test day or competition).
    public var targetDate: CalendarDay?
    /// Lifts whose 1RM matters most (e.g. squat, bench, deadlift).
    public var priorityLifts: [UUID]
    public var running: RunningGoal?
    /// Running or strength first in a hybrid plan. `nil` (every profile saved before this existed) means balanced.
    public var priority: DisciplinePriority?
    /// The single-entry format shipped before the calendar. Prefer `scheduledRuns` for reads.
    public var nextRun: PlannedRun?
    public private(set) var runningSchedule: [PlannedRun]?
    private var strengthSchedule: [PlannedStrength]?
    private var painReports: [RunPainReport]?

    /// Pain answers for recorded runs that have no planned entry (#256). Older backups have none.
    public var runPainReports: [RunPainReport] { painReports ?? [] }

    /// Replaces the report of the same run, or adds it. Keeps the newest `RunPainReport.keptCount`.
    public mutating func record(_ report: RunPainReport) {
        var reports = runPainReports.filter { !$0.matches(report) } + [report]
        reports.sort { $0.startedAt < $1.startedAt }
        painReports = Array(reports.suffix(RunPainReport.keptCount))
    }

    public var scheduledStrength: [PlannedStrength] { strengthSchedule ?? [] }

    public mutating func setStrengthSchedule(_ entries: [PlannedStrength]) {
        strengthSchedule = entries.isEmpty ? nil : entries
    }

    public var scheduledRuns: [PlannedRun] {
        runningSchedule ?? nextRun.map { [$0] } ?? []
    }

    public mutating func setRunningSchedule(_ entries: [PlannedRun]) {
        runningSchedule = entries
        nextRun = nil
    }

    mutating func restoreSchedules(from original: TrainingGoal) {
        runningSchedule = original.runningSchedule
        nextRun = original.nextRun
        strengthSchedule = original.strengthSchedule
    }

    public init(
        kind: Kind, targetDate: CalendarDay? = nil, priorityLifts: [UUID] = [],
        running: RunningGoal? = nil, nextRun: PlannedRun? = nil, priority: DisciplinePriority? = nil
    ) {
        self.kind = kind
        self.targetDate = targetDate
        self.priorityLifts = priorityLifts
        self.running = running
        self.nextRun = nextRun
        self.priority = priority
    }

    /// The priority to judge by: balanced unless the athlete chose one.
    public var effectivePriority: DisciplinePriority { priority ?? .balanced }
}

/// A period of training with one main focus, declared by the user or inferred from history.
public struct TrainingBlock: Hashable, Codable, Sendable {
    public var focus: TrainingFocus
    public var start: CalendarDay
    public var plannedWeeks: Int?
    /// `true` when the user chose it; `false` when inferred from logged sets.
    public var isDeclared: Bool
    /// "Strength block"; `nil` for blocks declared without a name.
    public var name: String?
    /// Routines trained in this block, in rotation order (a training plan, issue #34). Empty = no planned sessions.
    public var routineIDs: [UUID]
    /// Planned strength sessions a week; `nil` = one per routine.
    public var sessionsPerWeek: Int?
    /// Weeks added to the block to make up for missed sessions, so the same missed sessions are not counted twice.
    public var extendedWeeks: Int
    /// A declared muscle emphasis, when this block deliberately gives other muscles less work.
    public var specializedMuscles: Set<MuscleGroup>?
    /// The key an AI plan gave the block (`blocks[].id`), so a later plan can update it in place. Absent for blocks
    /// declared in the app and in older backups.
    public var planKey: String?
    /// Fewest and most strength sessions a week, around `sessionsPerWeek` (the target). Absent: the target.
    public var minSessionsPerWeek: Int?
    public var maxSessionsPerWeek: Int?
    /// Extra routines (skill, mobility, technique): offered, never counted as planned or missed.
    public var optionalRoutineIDs: [UUID]
    /// Changes to the volume and effort of single weeks of the block.
    public var weekAdjustments: [WeekAdjustment]
    /// Runs every week without a date, placed as planned runs when the plan is imported.
    public var runSessions: [RunSession]
    /// Eligible ranges for occurrences of routines in the weekly rotation.
    public var strengthWindows: [StrengthWindow]?

    public struct StrengthWindow: Hashable, Codable, Sendable {
        public let routineID: UUID
        /// 1-based occurrence of this routine within the block week.
        public let occurrence: Int
        /// 1-based block week, or nil for every week without an override.
        public let week: Int?
        /// Inclusive, zero-based bounds measured from the first day of the block week.
        public let startDay: Int
        public let endDay: Int

        public init(routineID: UUID, occurrence: Int, week: Int?, startDay: Int, endDay: Int) {
            self.routineID = routineID
            self.occurrence = occurrence
            self.week = week
            self.startDay = startDay
            self.endDay = endDay
        }
    }

    /// How one week of a block differs from the rest: fewer or more sets, easier or harder efforts, a shorter or
    /// longer run dose. Absent fields keep the block's prescription.
    public struct WeekAdjustment: Hashable, Codable, Sendable {
        /// 1-based week of the block.
        public var week: Int
        public var setsMultiplier: Double?
        /// Added to each set's target RPE.
        public var rpeOffset: Double?
        /// Multiplies the duration and distance of the block's run sessions that week.
        public var runDoseMultiplier: Double?
        /// Temporary contents of named routines in this week only. Absent targets inherit the base prescription.
        public var routineVariants: [RoutineVariant]?

        public init(week: Int, setsMultiplier: Double? = nil, rpeOffset: Double? = nil,
                    runDoseMultiplier: Double? = nil, routineVariants: [RoutineVariant]? = nil) {
            self.week = week
            self.setsMultiplier = setsMultiplier
            self.rpeOffset = rpeOffset
            self.runDoseMultiplier = runDoseMultiplier
            self.routineVariants = routineVariants
        }
    }

    public init(
        focus: TrainingFocus, start: CalendarDay, plannedWeeks: Int? = nil, isDeclared: Bool, name: String? = nil,
        routineIDs: [UUID] = [], sessionsPerWeek: Int? = nil, extendedWeeks: Int = 0,
        specializedMuscles: Set<MuscleGroup>? = nil, planKey: String? = nil, minSessionsPerWeek: Int? = nil,
        maxSessionsPerWeek: Int? = nil, optionalRoutineIDs: [UUID] = [], weekAdjustments: [WeekAdjustment] = [],
        runSessions: [RunSession] = [], strengthWindows: [StrengthWindow]? = nil
    ) {
        self.focus = focus
        self.start = start
        self.plannedWeeks = plannedWeeks
        self.isDeclared = isDeclared
        self.name = name
        self.routineIDs = routineIDs
        self.sessionsPerWeek = sessionsPerWeek
        self.extendedWeeks = extendedWeeks
        self.specializedMuscles = specializedMuscles
        self.planKey = planKey
        self.minSessionsPerWeek = minSessionsPerWeek
        self.maxSessionsPerWeek = maxSessionsPerWeek
        self.optionalRoutineIDs = optionalRoutineIDs
        self.weekAdjustments = weekAdjustments
        self.runSessions = runSessions
        self.strengthWindows = strengthWindows
    }

    /// Sessions a week the plan aims for: `sessionsPerWeek` (0 is a strength rest block), else one per routine and
    /// at least one.
    public var plannedSessionsPerWeek: Int {
        if let sessionsPerWeek { return max(0, sessionsPerWeek) }
        return max(1, routineIDs.count)
    }

    /// Sessions a week that count for adherence and missed sessions: the minimum when the plan gives a range.
    public var requiredSessionsPerWeek: Int {
        min(plannedSessionsPerWeek, max(0, minSessionsPerWeek ?? plannedSessionsPerWeek))
    }

    /// A block with no strength sessions planned: rest from lifting, not missed sessions.
    public var isStrengthRest: Bool { sessionsPerWeek == 0 }

    /// The adjustment of a 1-based week, if the plan gave one.
    public func adjustment(week: Int) -> WeekAdjustment? {
        weekAdjustments.last { $0.week == week }
    }

    /// The first day after the block, when its length is known.
    public func end(calendar: Calendar = .current) -> CalendarDay? {
        plannedWeeks.map { start.adding(days: $0 * 7, calendar: calendar) }
    }
}

extension TrainingBlock {
    private enum CodingKeys: String, CodingKey {
        case focus, start, plannedWeeks, isDeclared, name, routineIDs, sessionsPerWeek, extendedWeeks
        case specializedMuscles, planKey, minSessionsPerWeek, maxSessionsPerWeek, optionalRoutineIDs
        case weekAdjustments, runSessions, strengthWindows
    }

    /// Tolerant decoding (ADR-0018): blocks saved before plans existed have no name or routines.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            focus: try container.decode(TrainingFocus.self, forKey: .focus),
            start: try container.decode(CalendarDay.self, forKey: .start),
            plannedWeeks: try container.decodeIfPresent(Int.self, forKey: .plannedWeeks),
            isDeclared: try container.decode(Bool.self, forKey: .isDeclared),
            name: try container.decodeIfPresent(String.self, forKey: .name),
            routineIDs: try container.decodeIfPresent([UUID].self, forKey: .routineIDs) ?? [],
            sessionsPerWeek: try container.decodeIfPresent(Int.self, forKey: .sessionsPerWeek),
            extendedWeeks: try container.decodeIfPresent(Int.self, forKey: .extendedWeeks) ?? 0,
            specializedMuscles: try container.decodeIfPresent(Set<MuscleGroup>.self, forKey: .specializedMuscles),
            planKey: try container.decodeIfPresent(String.self, forKey: .planKey),
            minSessionsPerWeek: try container.decodeIfPresent(Int.self, forKey: .minSessionsPerWeek),
            maxSessionsPerWeek: try container.decodeIfPresent(Int.self, forKey: .maxSessionsPerWeek),
            optionalRoutineIDs: try container.decodeIfPresent([UUID].self, forKey: .optionalRoutineIDs) ?? [],
            weekAdjustments: try container.decodeIfPresent([WeekAdjustment].self, forKey: .weekAdjustments) ?? [],
            runSessions: try container.decodeIfPresent([RunSession].self, forKey: .runSessions) ?? [],
            strengthWindows: try container.decodeIfPresent([StrengthWindow].self, forKey: .strengthWindows)
        )
    }
}
