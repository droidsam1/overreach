import Domain
import Foundation

/// Everything the Plan screen shows, computed in one pure pass so it can run off the main actor.
public struct PlanAnalysis: Hashable, Sendable {
    /// The declared block covering today, or else the last block inferred from the sets.
    public var currentBlock: TrainingBlock?
    public var suggestion: BlockSuggestion
    public var plan: [PlannedBlock]
    public var findings: [BalanceFinding]
    /// Current lifts whose progression is stalled, with their next step (feeds the block suggestion).
    public var liftsToUnblock: [StalledLift]
    public var stalledLifts: Int { liftsToUnblock.count }
    public var deloads: [DetectedDeload]
    public var recentDeloadQuestions: [DetectedDeload]
    public var weeksSinceDeload: Int?
    public var lastRecoveryKind: LastRecovery.Kind?

    /// - Parameters:
    ///   - sessions: Training history (any order); the Plan reads the last year.
    ///   - exercises: Catalog by id, for muscles and default progression settings.
    ///   - settings: Stored per-exercise progression settings; missing ones use the exercise default.
    public static func run(
        profile: AthleteProfile,
        sessions: [StrengthSession],
        exercises: [UUID: Exercise],
        settings: [UUID: ProgressionSettings],
        now: Date,
        runs: [RunActivity] = [],
        routines: [Routine] = [],
        runReadFailed: Bool = false,
        recordings: [RecordedStrengthActivity] = [],
        calendar: Calendar = .current,
        symptomDays: Set<CalendarDay> = []
    ) -> PlanAnalysis {
        let today = CalendarDay(now, calendar: calendar)
        let analysisStart = today.adding(days: -DeloadDetection.historyDays, calendar: calendar)
            .startDate(in: calendar)
        let recentSessions = sessions.filter { $0.startedAt >= analysisStart }
        let index = ExposureIndex(sessions: recentSessions)
        let inferred = BlockAdvisor.inferBlocks(index: index, calendar: calendar)
        let current = FocusBalance.activeDeclaredBlock(in: profile, now: now, calendar: calendar) ?? inferred.last
        let completed = sessions.filter { $0.isCompleted(through: now) }
        let deloads = DeloadDetection.periods(
            sessions: completed, runs: runs, profile: profile, routines: routines, exercises: exercises,
            settings: settings, runReadFailed: runReadFailed, recordings: recordings, today: today, calendar: calendar
        )
        let lastRecovery = RecoveryHistory.lastRecovery(
            deloads: profile.deloads, detected: deloads, before: today, calendar: calendar
        )
        let deloadAge = lastRecovery.map { PlanReviewer.days(from: $0.lastDay, to: today, calendar: calendar) }
        let strengthBreak = profile.countsBreaksAutomatically
            ? RecoveryHistory.lastLongBreak(in: deloads, discipline: .strength, before: today, calendar: calendar)
            : nil
        let rebuilding = strengthBreak.map {
            RecoveryHistory.isRebuildingStrength(after: $0, on: today, calendar: calendar)
        } ?? false

        let currentIDs = LiftStatus.currentExerciseIDs(
            sessions: recentSessions, routines: routines, profile: profile, now: now, calendar: calendar
        )
        let lifts = LiftStatus.assessAll(
            index: index, exercises: exercises, stored: settings, routines: routines, now: now,
            weightUnit: profile.weightUnit, calendar: calendar, profile: profile, symptomDays: symptomDays
        )
        let liftsToUnblock = LiftsToUnblock.find(
            in: lifts, index: index, stored: settings, routines: routines, currentExerciseIDs: currentIDs
        )
        let stalled = liftsToUnblock.count

        return PlanAnalysis(
            currentBlock: current,
            suggestion: BlockAdvisor.suggestion(
                goal: profile.goal, current: current, today: today, stalledLifts: stalled, calendar: calendar
            ),
            plan: BlockAdvisor.plan(
                goal: profile.goal, current: current, today: today,
                recentlyDeloaded: rebuilding || (deloadAge.map { $0 <= 7 } ?? false),
                calendar: calendar
            ),
            findings: FocusBalance.findings(
                index: index, exercises: exercises, exerciseSettings: settings, profile: profile, now: now
            ),
            liftsToUnblock: liftsToUnblock,
            deloads: deloads,
            recentDeloadQuestions: RecoveryHistory.recentQuestions(
                in: deloads, after: lastRecovery, today: today, calendar: calendar
            ),
            weeksSinceDeload: deloadAge.map { $0 / 7 },
            lastRecoveryKind: lastRecovery?.kind
        )
    }
}
