import Domain
import Foundation

/// A proposed rest-of-week plan after the week went off script (ADR-0057, `week-replan`): missed sessions, several
/// amber or red days, or the end of an illness. Pure and deterministic. It moves, eases or postpones planned entries;
/// it never adds sessions and never makes up missed volume by cramming. Applying it needs the athlete's confirmation;
/// declining keeps the plan as it is. Identities, first dates and links to recordings stay (ADR-0040, ADR-0018).
public enum WeekReplanner {
    public static let evidence = EvidenceReference(key: "week-replan", level: .heuristic)
    public static let missedSessionEvidence = EvidenceReference(key: "missed-session-handling", level: .limited)
    /// Run/run and race spacing reused from `EasyRunAdvisor.canReschedule`.
    public static let spacingEvidence = EvidenceReference(key: "hybrid-priority-spacing", level: .heuristic)

    /// How much a planned session matters for the athlete's goal this week.
    public enum Priority: Int, Comparable, Hashable, Sendable {
        /// Taken when the week is busy: never missed, never moved.
        case optional
        /// Kept when it fits; a missed one is not made up.
        case supporting
        /// Protected: a missed one moves to a free, well-spaced day when there is one.
        case key

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Settings: Hashable, Sendable {
        /// Days back that a missed session can still be moved forward.
        public var missedLookbackDays = 6
        /// Consecutive amber or red days that trigger a re-plan.
        public var lowReadinessDays = 3
        /// Quality runs within this many days of a low-readiness streak or the end of an illness are eased or moved.
        public var protectedDaysAfterTrigger = 2
        /// Days after the last sick day whose quality runs are eased, not moved.
        public var illnessEaseDays = 2
        /// An eased run is an easy run of at most this many minutes (`easy-run-example`).
        public var easedMaximumMinutes = 30
        /// No long run is moved into this many days before a race; no quality run into `raceQualityDays`.
        public var raceLongRunDays = 7
        public var raceQualityDays = 2
        /// Heuristic comparison window and minimum reported session effort for race-week moves.
        public var effortHistoryDays = 28
        public var comparableRPE = 7.0
        public var comparableEffortDays = 7

        public init() {}
    }

    public struct Inputs: Sendable {
        public var goal: TrainingGoal
        /// Completed strength sessions of the last weeks; a dated entry is done when its routine was done on its day
        /// or later.
        public var sessions: [StrengthSession]
        /// Recorded runs; a planned run with a recording on its day is not missed even when it is not linked yet.
        public var recordedRuns: [RunActivity]
        public var effortReports: [RunEffortReport]
        public var routines: [Routine]
        public var exercises: [Exercise]
        /// Optional local matched observations, used only to describe otherwise tied feasible slots.
        public var pairingHistory: [RunLiftPairingComparison.GroupResult]
        /// The readiness light of recent days, today included when known.
        public var readiness: [CalendarDay: ReadinessLevel]
        /// Days the athlete checked in as sick.
        public var sickDays: Set<CalendarDay>
        /// The athlete reported unusual stress: missed key sessions are let go instead of moved.
        public var lifeStress: Bool
        /// Days the athlete cannot train. Nothing moves onto them.
        public var unavailableDays: Set<CalendarDay>

        public init(
            goal: TrainingGoal, sessions: [StrengthSession] = [], recordedRuns: [RunActivity] = [],
            readiness: [CalendarDay: ReadinessLevel] = [:], sickDays: Set<CalendarDay> = [], lifeStress: Bool = false,
            unavailableDays: Set<CalendarDay> = [], routines: [Routine] = [], exercises: [Exercise] = [],
            effortReports: [RunEffortReport] = [], pairingHistory: [RunLiftPairingComparison.GroupResult] = []
        ) {
            self.pairingHistory = pairingHistory
            self.routines = routines
            self.exercises = exercises
            self.goal = goal
            self.sessions = sessions
            self.recordedRuns = recordedRuns
            self.effortReports = effortReports
            self.readiness = readiness
            self.sickDays = sickDays
            self.lifeStress = lifeStress
            self.unavailableDays = unavailableDays
        }
    }

    public enum Trigger: Hashable, Sendable {
        case missedRun(id: UUID, day: CalendarDay)
        case missedStrength(id: UUID, day: CalendarDay)
        case lowReadiness(days: Int)
        case illnessEnded(lastSickDay: CalendarDay)
    }

    public enum Change: Hashable, Sendable {
        /// A key run moves to a free day; it keeps its identity and first date.
        case moveRun(id: UUID, from: CalendarDay, target: CalendarDay)
        /// A quality run becomes an easy run of `minutes` on the same day.
        case easeRun(id: UUID, day: CalendarDay, from: PlannedRun.Purpose, minutes: Int)
        /// A supporting run gives its day to a moved key session; it stays in the plan as postponed.
        case postponeRun(id: UUID, day: CalendarDay)
        /// A key strength session moves to a free day.
        case moveStrength(id: UUID, routineID: UUID, from: CalendarDay, target: CalendarDay)
    }

    /// Why a change or a decision was made, for the explanation.
    public enum Reason: Hashable, Sendable {
        case missedKeySession
        case lowReadiness(days: Int)
        case backFromIllness
        case makesRoomForKeySession
        /// A missed session that is not made up, and why.
        case notMadeUp(id: UUID, day: CalendarDay, because: NotMadeUp)
    }

    public enum NotMadeUp: Hashable, Sendable {
        /// Easy and supporting sessions are let go: making up volume adds fatigue, not fitness.
        case supporting
        /// No free day keeps the spacing from other hard sessions and races.
        case noFreeDay
        /// A long run is not added in the days before a race.
        case raceSoon
        /// Missed during an illness: come back gradually instead.
        case illness
        /// The athlete reported unusual stress.
        case lifeStress
    }

    /// A race-week move needs a separate review when comparable effort is unestablished.
    public struct EffortReview: Hashable, Sendable {
        public let runID: UUID
        public let raceWeek: Bool
        public let daysSinceRun: Int?
        public let comparableMinutes: Int?
        public let proposedMinutes: Int?
        public let replacedMinutes: Int?
        public var needsEasierReview: Bool { raceWeek && comparableMinutes == nil }
        public var minuteDifference: Int? {
            guard let proposedMinutes, let replacedMinutes else { return nil }
            return proposedMinutes - replacedMinutes
        }
    }

    public struct Proposal: Hashable, Sendable {
        public let pairingContexts: [PairingContext]
        public let moveCosts: [MoveCost]
        public let effortReviews: [EffortReview]
        public var requiresEasierChoice: Bool { effortReviews.contains { $0.needsEasierReview } }

        /// Keep other edits and replace only unverified race-week moves with easy runs.
        public func easierApplied(to goal: TrainingGoal) -> TrainingGoal {
            var updated = applied(to: goal)
            let ids = Set(effortReviews.filter { $0.needsEasierReview }.map(\.runID))
            updated.setRunningSchedule(updated.scheduledRuns.map {
                ids.contains($0.id) ? $0.easingTo(minutes: min(30, $0.durationMinutes ?? 30)) : $0
            })
            return updated
        }

        public let triggers: [Trigger]
        public let changes: [Change]
        public let reasons: [Change: Reason]
        /// Missed sessions that stay missed, with the reason.
        public let notMadeUp: [Reason]
        /// The whole schedule after the changes, entries in their original order.
        public let runs: [PlannedRun]
        public let strength: [PlannedStrength]
        /// Same-day run and strength pairs of that schedule, acute fatigue apart from long-term interference.
        public let pairings: [PlannedPairing]

        public var evidence: [EvidenceReference] {
            [WeekReplanner.evidence, WeekReplanner.missedSessionEvidence,
             WeekReplanner.spacingEvidence, ConcurrentFatigue.evidence]
        }

        /// Stable across recomputation of the same situation, so a declined proposal can be remembered.
        public var key: String {
            changes.map { change in
                switch change {
                case let .moveRun(id, from, target): "move:\(id):\(from):\(target)"
                case let .easeRun(id, day, _, minutes): "ease:\(id):\(day):\(minutes)"
                case let .postponeRun(id, day): "postpone:\(id):\(day)"
                case let .moveStrength(id, _, from, target): "lift:\(id):\(from):\(target)"
                }
            }.sorted().joined(separator: "|")
        }

        /// The goal with the proposed schedule. Applying the same proposal twice gives the same goal.
        public func applied(to goal: TrainingGoal) -> TrainingGoal {
            var updated = goal
            updated.setRunningSchedule(runs)
            updated.setStrengthSchedule(strength)
            return updated
        }
    }

    // MARK: - Priority

    /// Races are always key. Quality runs are key unless strength comes first; dated strength is key unless running
    /// comes first. Easy runs support; optional runs are optional.
    public static func priority(of run: PlannedRun, goal: TrainingGoal) -> Priority {
        if run.isOptional || run.purpose == .rest { return .optional }
        if run.purpose == .race { return .key }
        if isQuality(run) { return goal.effectivePriority == .strength ? .supporting : .key }
        return .supporting
    }

    public static func priority(of entry: PlannedStrength, goal: TrainingGoal) -> Priority {
        guard entry.routineID != nil else { return .optional }
        return goal.effectivePriority == .running ? .supporting : .key
    }

    static func isQuality(_ run: PlannedRun) -> Bool {
        [.intervals, .tempo, .threshold, .long].contains(run.purpose)
    }

    // MARK: - Proposal

    /// `nil` when nothing needs to change, or while the athlete is sick (the illness pathway decides then).
    public static func propose(
        _ inputs: Inputs, today: CalendarDay, calendar: Calendar = .current, settings: Settings = .init()
    ) -> Proposal? {
        guard let result = assessment(inputs, today: today, calendar: calendar, settings: settings),
              !result.changes.isEmpty else { return nil }
        return result
    }

    /// Includes a read-only result when missed sessions cannot be placed.
    public static func assessment(
        _ inputs: Inputs, today: CalendarDay, calendar: Calendar = .current, settings: Settings = .init()
    ) -> Proposal? {
        guard !inputs.sickDays.contains(today) else { return nil }
        var plan = WeekReplanPlan(
            goal: inputs.goal, inputs: inputs, today: today, calendar: calendar, settings: settings
        )
        plan.handleIllnessEnd()
        plan.handleLowReadiness()
        plan.handleMissedSessions()
        let constrained = plan.notMadeUp.contains { reason in
            switch reason {
            case .notMadeUp(_, _, .noFreeDay), .notMadeUp(_, _, .raceSoon): true
            default: false
            }
        }
        guard !plan.changes.isEmpty || constrained else { return nil }
        return Proposal(
            pairingContexts: plan.pairingContexts, moveCosts: plan.finalizedMoveCosts(),
            effortReviews: plan.effortReviews,
            triggers: plan.triggers, changes: plan.changes,
            reasons: plan.reasons, notMadeUp: plan.notMadeUp,
            runs: plan.goal.scheduledRuns, strength: plan.goal.scheduledStrength, pairings: plan.plannedPairings()
        )
    }
}
