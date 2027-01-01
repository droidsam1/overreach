import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// The live session logger (phase 1). Targets come from the progression engine; only completed sets are saved.
@MainActor
@Observable
public final class WorkoutModel {
    public internal(set) var catalog: [Exercise] = []
    public internal(set) var priorityStrengthLifts: Set<UUID> = []
    /// Start time of the session in progress; `nil` when no session is open.
    public internal(set) var startedAt: Date?
    public var sessionName = "Workout" {
        didSet { saveDraft() }
    }
    public var autoAdjustPendingSets = false {
        didSet { saveDraft() }
    }

    public private(set) var adjustmentPilotResults: [String] = []

    /// Notes on the whole session (sleep, how it felt). Saved trimmed; empty = none.
    public var sessionNotes = "" {
        didSet { saveDraft() }
    }
    /// Declared focus of the session; `nil` = automatic (per exercise). Change it with `setSessionFocus(_:)`.
    public internal(set) var sessionFocus: TrainingFocus? {
        didSet { saveDraft() }
    }
    /// The routine the session was started from: its prescriptions set sets and reps, and the saved session
    /// remembers it so the plan knows which session comes next.
    public internal(set) var sessionRoutine: Routine?
    var rotationRPECap: Double?
    let cycleLogs: (any CycleLogRepository)?
    /// The option chosen on Today that shapes this session.
    var cycleOption: CycleSessionOption?
    var preparedCycleOption: CycleSessionOption?
    var usesLightLoad = false
    var rotationCap: RotationAdjustment.Outcome?
    var startsFromRotationHistory = false
    var workoutDose: WorkoutDose?
    var setsBeforeShortening: ShorterSessionUndo? {
        didSet { saveDraft() }
    }
    public var canUndoShortening: Bool { setsBeforeShortening != nil }
    public internal(set) var routinePreview: RoutinePreview?
    public var routineAdaptationNotice: String? { workoutDose?.reason }
    /// Exercises of the session in progress. Views bind to it directly (`$model.exercises`).
    public internal(set) var pairNotice: String?
    public internal(set) var pairs: [ExercisePair] = [] {
        didSet { saveDraft() }
    }
    public var exercises: [DraftExercise] = [] {
        didSet {
            reconcileRecommendations()
            saveDraft()
        }
    }
    /// Next-set outcomes of the open workout; `nil` when it is not recorded (ADR-0073).
    @ObservationIgnored var recommendationLog: RecommendationLog?
    @ObservationIgnored var recommendationProfile = AthleteProfile()
    /// Lets tests run as a build with a newer rule revision.
    @ObservationIgnored var installedPolicy: PolicyRevision?
    enum Failure {
        case loadExercises, saveFocus, saveSession, loadHistory
    }

    var failure: Failure?
    public var canRetryFinish: Bool { failure == .saveSession }

    public var errorMessage: String? {
        switch failure {
        case .loadExercises: L10n.text("Could not load exercises.")
        case .saveFocus: L10n.text("Could not save the exercise focus. Try again.")
        case .saveSession: L10n.text("Could not save the session. It is still open.")
        case .loadHistory: L10n.text("Could not read your history, so these targets may be off.")
        case nil: nil
        }
    }
    public internal(set) var isSavingProgression = false
    public internal(set) var effortSaveError: String?
    @ObservationIgnored var failedEffortScale: EffortScale?
    public internal(set) var progressionSaveError: String?
    /// The summary of the session just finished; set it to `nil` to dismiss it.
    public var summary: SessionReport?
    /// The rest between sets.
    public let rest: RestTimerModel

    public var isSessionActive: Bool { startedAt != nil }
    public internal(set) var isPreparingSession = false
    public private(set) var isSavingSession = false
    public internal(set) var isRecoveringDraft = false
    public internal(set) var draftErrorMessage: String?
    public internal(set) var draftNotice: String?
    public var needsDraftRecovery: Bool { pendingDraft != nil || isDraftUnreadable }
    public var recoverableWorkoutName: String? { pendingDraft?.name }
    public var recoverableWorkoutStart: Date? { pendingDraft?.startedAt }
    public var canResumeWorkout: Bool { pendingDraft != nil }

    var sessionID: UUID?
    var pendingDraft: WorkoutDraft?
    var isDraftUnreadable = false

    /// How effort is logged and shown (Settings for the athlete; changed from the logging guide).
    public internal(set) var effortScale = EffortScale.rpe
    public internal(set) var weightUnit = WeightUnit.kilograms
    var format: Format { Format(weightUnit: weightUnit) }
    /// The plan of an accepted deload week covering today (ADR-0027): targets are reduced while it lasts.
    public internal(set) var deloadPlan: DeloadPlan?
    /// The plan's adjustment for this week of the running block; a deload wins over it.
    var plannedWeek: (week: Int, adjustment: TrainingBlock.WeekAdjustment)?
    /// "Deload week: targets have fewer sets and less load until Sunday 23 November."
    public var deloadNotice: String? {
        guard (isSessionActive ? sessionDose.deload : deloadPlan) != nil else { return nil }
        return L10n.text("Deload week: today's targets have fewer sets, less load and easier efforts.")
    }
    var currentDose: WorkoutDose {
        if let deloadPlan { return .reactiveDeload(stressAware: deloadPlan == .stressAware) }
        if let plannedWeek { return .plannedWeek(plannedWeek.week, plannedWeek.adjustment) }
        return .original
    }

    var sessionDose: WorkoutDose { workoutDose ?? currentDose }

    public var showsRepsInReserve: Bool { effortScale == .repsInReserve }

    /// Asks before finishing when some exercises are unfinished (see `unfinishedExplanation`).
    public var isConfirmingUnfinished = false

    /// Names of exercises with some working sets done and others not, e.g. when the session ends early.
    public var unfinishedExerciseNames: [String] {
        exercises.filter(Self.isUnfinished).map(\.name)
    }

    public var unfinishedExplanation: String {
        L10n.format(
            "Unfinished: {1}. If you stopped early, leave them out of your progression so your next targets stay "
                + "right. The work is saved either way.",
            unfinishedExerciseNames.joined(separator: ", ")
        )
    }

    /// An optional general warm-up, suggested until the first set is done.
    public var generalWarmUpTip: String? {
        guard isSessionActive, !exercises.contains(where: { $0.sets.contains(where: \.isDone) }) else { return nil }
        return L10n.format(
            "Optional: 5–10 minutes of easy cardio before lifting tends to help. ({1})",
            WarmUpEvidence.general.level.displayName
        )
    }

    /// Exercises offered by the "Add exercise" picker.
    public var exerciseChoices: [ExerciseChoice] { Exercise.byDisplayName(catalog).map(ExerciseChoice.init) }

    /// Focus values for the session focus picker ("Auto" = `nil` is added by the view).
    public let focusOptions: [Option<TrainingFocus>] = Option.trainingFocuses

    let workouts: any WorkoutRepository
    let routines: (any RoutineRepository)?
    let draftStore: (any WorkoutDraftStore)?
    let exerciseRepository: any ExerciseRepository
    let progression: any ProgressionSettingsRepository
    let backup: (any BackupService)?
    private let health: (any HealthWorkoutWriter)?
    let profiles: (any ProfileRepository)?
    var strengthMaintenance: StrengthMaintenanceIntent?
    let diagnostics: any DiagnosticSink
    @ObservationIgnored var diagnosticTask: Task<Void, Never>?
    @ObservationIgnored var lastDraftSaveOutcome: DiagnosticOutcome?
    let clock: @Sendable () -> Date

    /// How far back history is read to compute targets and stalls.
    static let historyWindow = ProgressionTargets.historyWindow

    public init(
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        progression: any ProgressionSettingsRepository,
        backup: (any BackupService)? = nil,
        health: (any HealthWorkoutWriter)? = nil,
        restAlerts: (any RestAlertScheduler)? = nil,
        profiles: (any ProfileRepository)? = nil,
        draftStore: (any WorkoutDraftStore)? = nil,
        routines: (any RoutineRepository)? = nil,
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal(),
        cycleLogs: (any CycleLogRepository)? = nil,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.workouts = workouts
        self.routines = routines
        self.draftStore = draftStore
        self.exerciseRepository = exercises
        self.progression = progression
        self.backup = backup
        self.health = health
        self.profiles = profiles
        self.cycleLogs = cycleLogs
        self.clock = clock
        self.diagnostics = diagnostics
        rest = RestTimerModel(alerts: restAlerts, diagnostics: diagnostics, clock: clock)
        rest.onChange = { [weak self] in self?.saveDraft() }
        readSavedDraft()
    }

    // swiftlint:disable:next function_parameter_count
    func performanceDraft(
        _ exercise: Exercise, id: UUID, resolved: RoutineExerciseTargets.Result,
        context: Preparation, stored: ProgressionSettings?, maintenanceActive: Bool
    ) -> DraftExercise {
        let sets = resolved.sets.enumerated().map { index, set in
            var draft = DraftSet(weightKg: set.weightKg, reps: set.reps,
                                 durationSeconds: set.durationSeconds, distanceMeters: set.distanceMeters)
            if resolved.target.sets.indices.contains(index) { draft.prescriptionIndex = index }
            return draft
        }
        return DraftExercise(
            id: id, exercise: exercise, target: resolved.target, status: .notEnoughData, sets: sets,
            focus: stored?.focus ?? context.focus, isFocusInferred: false, restSeconds: 90...180,
            appliedSettings: stored, scheme: .default, effortScale: effortScale,
            isReducedDay: context.isReduced || maintenanceActive
        )
    }

    /// Saves the completed sets with the notes and closes the session. Returns `false` if saving failed (the draft
    /// is kept). Notes of exercises without completed sets are dropped with them. With `countingUnfinished` false,
    /// unfinished exercises are saved but do not count for progression.
    @discardableResult
    public func finish(countingUnfinished: Bool = true) async -> Bool {
        isConfirmingUnfinished = false
        guard let sessionID, let startedAt, !isSavingSession, !isPreparingSession else { return false }
        let now = clock()
        let entries = exercises.compactMap { exercise -> ExerciseEntry? in
            let done = exercise.sets.filter(\.isDone).map { set in
                let kind: SetKind = set.isWarmUp ? .warmup : set.isDropSet == true ? .dropSet : .working
                return WorkoutSet(
                    id: set.id, kind: kind, weightKg: set.weightKg, reps: set.reps, rpe: set.rpe,
                    durationSeconds: set.durationSeconds, distanceMeters: set.distanceMeters,
                    completedAt: set.completedAt ?? now, differentExecutionStandard: set.differentExecutionStandard
                )
            }
            return done.isEmpty ? nil : ExerciseEntry(
                id: exercise.id, exerciseID: exercise.exercise.id, sets: done, notes: Self.trimmedOrNil(exercise.notes),
                countsForProgression: rotationRPECap == nil && exercise.isReducedDay != true
                    && exercise.isVolumeTrialIncrease != true
                    && (countingUnfinished || !Self.isUnfinished(exercise)),
                equipmentAdjustedTarget: exercise.recordedEquipmentTarget,
                recordedStrengthTarget: exercise.recordedStrengthTarget
            )
        }
        guard !entries.isEmpty else {
            guard clearStoredDraft() else { return false }
            trace(.workoutCompletion, .empty)
            close()
            return true
        }
        var finished = StrengthSession(
            id: sessionID, name: sessionName, startedAt: startedAt, endedAt: now, entries: entries,
            notes: Self.trimmedOrNil(sessionNotes), focus: sessionFocus,
            routineID: startsFromRotationHistory ? nil : sessionRoutine?.id,
            rotationCap: rotationCap
                ?? rotationRPECap.map { .init(action: .capped, maximumRPE: $0) },
            pairs: pairs.isEmpty ? nil : pairs
        )
        let targets = Dictionary(
            exercises.map { ($0.exercise.id, $0.effectiveTarget) }, uniquingKeysWith: { first, _ in first }
        )
        let resolved = recommendationLog?.resolved(with: exercises)
        isSavingSession = true
        finished.recommendationLog = await recommendationLogToSave(resolved, startedAt: startedAt)
        do {
            try await workouts.save(finished)
        } catch {
            trace(.workoutCompletion, error is CancellationError ? .cancelled : .failed(reason: .persistence))
            isSavingSession = false
            failure = .saveSession
            return false
        }

        trace(.workoutCompletion, .succeeded)
        // If the app stops after the commit but before cleanup, resume finds the finished session by this same ID.
        if !clearStoredDraft() {
            pendingDraft = draft
        }
        adjustmentPilotResults = AdjustmentPilot.results(for: exercises)
        close()
        summary = await makeSummary(of: finished, targets: targets, now: now)
        isSavingSession = false
        await backup?.backUpIfConfigured(now: now)
        await health?.sync(finished)
        return true
    }

    func recentSessions(now: Date) async -> [StrengthSession] {
        do {
            return try await workouts.completeSessions(from: now.addingTimeInterval(-Self.historyWindow), to: now)
        } catch {
            warnAboutTargets()
            return []
        }
    }

    private static func trimmedOrNil(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func warnAboutTargets() {
        failure = .loadHistory
    }
}
