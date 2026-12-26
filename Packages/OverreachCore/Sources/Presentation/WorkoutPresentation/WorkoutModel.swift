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
    public internal(set) var progressionSaveError: String?
    /// The summary of the session just finished; set it to `nil` to dismiss it.
    public var summary: SessionReport?
    /// The rest between sets.
    public let rest: RestTimerModel

    public var isSessionActive: Bool { startedAt != nil }
    public internal(set) var isPreparingSession = false
    public private(set) var isSavingSession = false
    public private(set) var isRecoveringDraft = false
    public private(set) var draftErrorMessage: String?
    public internal(set) var draftNotice: String?
    public var needsDraftRecovery: Bool { pendingDraft != nil || isDraftUnreadable }
    public var recoverableWorkoutName: String? { pendingDraft?.name }
    public var recoverableWorkoutStart: Date? { pendingDraft?.startedAt }
    public var canResumeWorkout: Bool { pendingDraft != nil }

    var sessionID: UUID?
    private var pendingDraft: WorkoutDraft?
    private var isDraftUnreadable = false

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

    private let workouts: any WorkoutRepository
    private let routines: (any RoutineRepository)?
    private let draftStore: (any WorkoutDraftStore)?
    let exerciseRepository: any ExerciseRepository
    let progression: any ProgressionSettingsRepository
    let backup: (any BackupService)?
    private let health: (any HealthWorkoutWriter)?
    let profiles: (any ProfileRepository)?
    var strengthMaintenance: StrengthMaintenanceIntent?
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
        self.clock = clock
        rest = RestTimerModel(alerts: restAlerts, clock: clock)
        rest.onChange = { [weak self] in self?.saveDraft() }
        readSavedDraft()
    }

    /// Preview only: no mutation until the athlete confirms the changed prescription.
    public func substitutionPreview(
        for id: DraftExercise.ID, substitute: Exercise, focus: TrainingFocus?, feasible: Bool
    ) async -> SubstitutionPreview? {
        guard let original = exercises.first(where: { $0.id == id }),
              substitute.id != original.exercise.id else { return nil }
        let pending = original.workingSets.filter { !$0.isDone }
        guard !pending.isEmpty else { return nil }
        let count = pending.count
        let focus = priorityStrengthLifts.contains(original.exercise.id) ? TrainingFocus.strength : focus
        let now = clock()
        let sessions = await recentSessions(now: now)
        let context = Preparation(routine: nil, focus: focus, dose: sessionDose, cap: rotationRPECap, primed: true)
        var replacement = await prepare(substitute, id: UUID(), context: context, sessions: sessions, now: now)
        let comparable = substitute.equipment != .bodyweight
            && ExerciseExposure.history(of: substitute.id, in: sessions).count >= 2
        replacement.prepareSubstitution(
            original: original, count: count, comparable: comparable,
            carriesIntent: focus == .hypertrophy && permitsSubstitutionDose(original)
        )
        replacement.focus = focus
        replacement.isFocusInferred = false
        replacement.restSeconds = FocusPrescription.for(focus ?? .hypertrophy).restSeconds
        let choice = substitutionChoices(for: original, query: "", focus: focus, feasible: feasible)
            .first { $0.id == substitute.id }
        return SubstitutionPreview(
            original: original, replacement: replacement,
            basis: comparable
                ? L10n.text("Based on this exercise's own history. Confirm the equipment and starting load.")
                : L10n.text(
                    "First-set calibration: choose a conservative load or difficulty, then adjust reps and effort."
                ),
            explanation: choice?.explanation ?? L10n.text("Goal preservation is unconfirmed.")
        )
    }

    @discardableResult
    public func applySubstitution(_ preview: SubstitutionPreview, load: String, difficulty: String) -> Bool {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == preview.original.id }),
              exercises[index] == preview.original else { return false }
        var replacement = preview.replacement
        let bodyweight = replacement.exercise.equipment == .bodyweight
        let weight = bodyweight ? nil : parsedLoad(load)
        guard preview.canApply(load: load, difficulty: difficulty), bodyweight || weight != nil else {
            return false
        }
        pairs.removeAll { $0.contains(preview.original.exercise.id) }
        rest.stop()
        for position in replacement.sets.indices { replacement.sets[position].weightKg = weight }
        for position in replacement.target.sets.indices { replacement.target.sets[position].weightKg = weight }
        if bodyweight { replacement.notes = difficulty }
        var original = exercises[index]
        if original.sets.contains(where: \.isDone) {
            let kept = original.workingSets.enumerated().filter { $0.element.isDone }
            let unavailable = Set(original.unavailableSetIndices ?? [])
            let retiredUnavailable = kept.enumerated().compactMap { newIndex, entry in
                unavailable.contains(entry.element.prescriptionIndex ?? entry.offset) ? newIndex : nil
            }
            original.target = ExerciseTarget(sets: kept.compactMap { offset, set in
                let targetIndex = set.prescriptionIndex ?? offset
                return original.effectiveTarget.sets.indices.contains(targetIndex)
                    ? original.effectiveTarget.sets[targetIndex] : nil
            }, reasons: original.target.reasons)
            original.sets = original.sets.filter(\.isDone)
            var position = 0
            for offset in original.sets.indices where !original.sets[offset].isWarmUp {
                original.sets[offset].prescriptionIndex = position
                position += 1
            }
            original.unavailableSetIndices = retiredUnavailable
            original.firstProgressionChoices = nil
            exercises[index] = original
            exercises.insert(replacement, at: index + 1)
        } else {
            exercises[index] = replacement
        }
        return true
    }

    public func equipmentLoadText(for id: DraftExercise.ID) -> String {
        guard let exercise = exercises.first(where: { $0.id == id }) else { return "" }
        let load = exercise.appliedSettings?.incrementKg
            ?? ProgressionSettings.defaultIncrement(for: exercise.exercise.equipment, weightUnit: weightUnit)
        return format.weightNumber(load, maxFractionDigits: 4)
    }

    private func parsedLoad(_ text: String) -> Double? {
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = try? Double(input, format: .number.locale(format.locale))
        guard let load = weightUnit.kilograms(from: parsed), load.isFinite, load >= 0 else { return nil }
        return load
    }

    private func equipmentAlternative(
        for id: DraftExercise.ID, load: String, differentEquipment: Bool = false
    ) -> EquipmentLoadAlternative? {
        guard let exercise = exercises.first(where: { $0.id == id }), exercise.canAdjustLoad,
              let weight = parsedLoad(load) else { return nil }
        let pending = exercise.target.sets.enumerated().filter { !exercise.isCompletedWorkingSet(at: $0.offset) }
        if !differentEquipment, rotationRPECap != nil,
           pending.contains(where: { weight > ($0.element.weightKg ?? 0) }) { return nil }
        if differentEquipment || weight == 0 {
            guard !differentEquipment || exercise.canUseNonComparableWeight else { return nil }
            return EquipmentLoadAlternative(
                sets: pending.map {
                    PlannedSet(weightKg: weight, reps: $0.element.reps, targetRPE: $0.element.targetRPE)
                },
                changesDemand: !differentEquipment
            )
        }
        return EquipmentLoadAlternative(sets: pending.map(\.element), scheme: exercise.scheme, availableKg: weight)
    }

    public func equipmentPreview(
        for id: DraftExercise.ID, load: String, differentEquipment: Bool = false
    ) -> EquipmentTargetPreview? {
        guard let alternative = equipmentAlternative(for: id, load: load, differentEquipment: differentEquipment),
              let first = alternative.sets.first, let weight = first.weightKg else { return nil }
        let reps = alternative.sets.map { String($0.reps) }.joined(separator: "/")
        return EquipmentTargetPreview(
            sets: L10n.format(
                "{1} × {2} at {3}", format.weight(weight), reps,
                effortScale.text(rpe: first.targetRPE, format: format)
            ),
            changesDemand: alternative.changesDemand
        )
    }

    public func useAvailableLoad(_ load: String, for id: DraftExercise.ID, differentEquipment: Bool) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == id }),
              let alternative = equipmentAlternative(
                  for: id, load: load, differentEquipment: differentEquipment
              ) else { return }
        var exercise = exercises[index]
        var pending = alternative.sets.makeIterator()
        let planned = exercise.target.sets.enumerated().map { index, set in
            exercise.isCompletedWorkingSet(at: index) ? set : pending.next() ?? set
        }
        withdrawRewrittenSuggestions(for: exercise)
        exercise.applyEquipmentTarget(ExerciseTarget(sets: planned, reasons: [.equipmentAdjusted]), confirmsLoad: true)
        exercise.differentEquipment = differentEquipment
        if differentEquipment {
            exercise.status = .notEnoughData
            exercise.stallFacts = nil
        }
        exercises[index] = exercise
    }

    public func canSaveLoadIncrement(_ text: String, for id: DraftExercise.ID) -> Bool {
        guard let load = parsedLoad(text), let exercise = exercises.first(where: { $0.id == id }) else { return false }
        let current = exercise.appliedSettings?.incrementKg
            ?? ProgressionSettings.defaultIncrement(for: exercise.exercise.equipment, weightUnit: weightUnit)
        return abs(load - current) > 0.0001
    }

    public func saveLoadIncrement(_ text: String, for id: DraftExercise.ID) async -> Bool {
        guard let sessionID, !isSavingSession, !isPreparingSession,
              let exercise = exercises.first(where: { $0.id == id }), let increment = parsedLoad(text),
              canSaveLoadIncrement(text, for: id) else { return false }
        var settings: ProgressionSettings
        do {
            let stored = try await progression.progressionSettings(for: exercise.exercise.id)
            settings = ProgressionTargets.settings(
                for: exercise.exercise, stored: stored, focus: sessionFocus, weightUnit: weightUnit
            )
            settings.incrementKg = increment
            try await progression.save(settings, for: exercise.exercise.id)
        } catch {
            return false
        }

        let refreshed = await prepare(exercise.exercise, id: id, storedOverride: settings)
        guard self.sessionID == sessionID, !isSavingSession,
              let index = exercises.firstIndex(where: { $0.id == id }) else { return true }
        var current = exercises[index]
        withdrawRewrittenSuggestions(for: current)
        current.applyEquipmentTarget(refreshed.target)
        current.appliedSettings = refreshed.appliedSettings
        if current.differentEquipment != true {
            current.status = refreshed.status
            current.stallFacts = refreshed.stallFacts
        }
        current.warmUpPlan = refreshed.warmUpPlan
        exercises[index] = current
        return true
    }

    /// Brings the session up to date after progression settings changed elsewhere. Only affected exercises are
    /// touched, so typed values survive; exercises with completed sets keep their sets and update the target.
    public func applySettingsChanges() async {
        await loadProfilePreferences()
        guard !canUndoShortening else { return }
        guard let sessionID, !isSavingSession, !isPreparingSession else { return }
        for current in exercises {
            let stored: ProgressionSettings?
            do {
                stored = try await progression.progressionSettings(for: current.exercise.id)
            } catch {
                continue
            }
            guard stored != current.appliedSettings, current.unavailableSetIndices == nil else { continue }
            var refreshed = await prepare(current.exercise, id: current.id)
            guard self.sessionID == sessionID, !isSavingSession else { return }
            guard let position = exercises.firstIndex(where: { $0.id == current.id }) else { continue }
            refreshed.notes = exercises[position].notes
            if exercises[position].sets != current.sets || exercises[position].sets.contains(where: \.isDone) {
                refreshed.sets = exercises[position].sets
            } else {
                withdrawRewrittenSuggestions(for: exercises[position])
            }
            exercises[position] = refreshed
        }
        reconcilePairs()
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

    /// Finishes, or asks first when some exercises are unfinished (`isConfirmingUnfinished`).
    public func requestFinish() async {
        guard !isSavingSession, !isPreparingSession else { return }
        if unfinishedExerciseNames.isEmpty {
            await finish()
        } else {
            isConfirmingUnfinished = true
        }
    }

    nonisolated private static func isUnfinished(_ exercise: DraftExercise) -> Bool {
        let working = exercise.workingSets
        return working.contains(where: \.isDone)
            && working.contains { !$0.isDone && $0.isSkipped != true }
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
                WorkoutSet(
                    id: set.id, kind: set.isWarmUp ? .warmup : .working, weightKg: set.weightKg, reps: set.reps, rpe: set.rpe,
                    durationSeconds: set.durationSeconds, distanceMeters: set.distanceMeters,
                    completedAt: set.completedAt ?? now
                )
            }
            return done.isEmpty ? nil : ExerciseEntry(
                id: exercise.id, exerciseID: exercise.exercise.id, sets: done, notes: Self.trimmedOrNil(exercise.notes),
                countsForProgression: rotationRPECap == nil && exercise.isReducedDay != true
                    && (countingUnfinished || !Self.isUnfinished(exercise)),
                equipmentAdjustedTarget: exercise.recordedEquipmentTarget,
                recordedStrengthTarget: exercise.recordedStrengthTarget
            )
        }
        guard !entries.isEmpty else {
            guard clearStoredDraft() else { return false }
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
            isSavingSession = false
            failure = .saveSession
            return false
        }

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

    private func makeSummary(
        of session: StrengthSession, targets: [UUID: ExerciseTarget], now: Date
    ) async -> SessionReport {
        let history = (try? await workouts.sessions(from: now.addingTimeInterval(-Self.historyWindow), to: now)) ?? []
        let settings = (try? await progression.allProgressionSettings()) ?? [:]
        let goal = try? await profiles?.profile().goal
        let review = SessionReviewer.review(
            session, targets: targets, history: history, exercises: catalog, settings: settings,
            routine: sessionRoutine, weightUnit: weightUnit, goal: goal
        )
        return SessionReport(
            review: review, effortScale: effortScale, format: format, goal: goal,
            routine: routines == nil ? nil : sessionRoutine, settings: settings
        )
    }

    public func applyVolumeChange(_ change: RoutineVolumeChange, sets: Int) async -> Bool {
        guard let routines else { return false }
        return await change.apply(sets: sets, to: routines, backup: backup, now: clock())
    }

    @discardableResult
    public func discard() -> Bool {
        let mayHavePendingRestAlert = pendingDraft?.rest != nil || isDraftUnreadable
        guard !isPreparingSession, !isSavingSession, !isRecoveringDraft, clearStoredDraft() else { return false }
        close(cancelPendingRestAlert: mayHavePendingRestAlert)
        return true
    }

    private func close(cancelPendingRestAlert: Bool = false) {
        startedAt = nil
        sessionID = nil
        recommendationLog = nil
        rest.stop(cancelPendingAlert: cancelPendingRestAlert)
        exercises = []
        failure = nil
    }

    // MARK: Draft recovery

    public func resumeSavedWorkout() async {
        guard let pendingDraft, !isRecoveringDraft, !isSavingSession, !isSessionActive else { return }
        isRecoveringDraft = true
        defer { isRecoveringDraft = false }
        do {
            if try await workouts.containsSession(id: pendingDraft.id) {
                if clearStoredDraft() {
                    if pendingDraft.rest != nil {
                        rest.stop(cancelPendingAlert: true)
                    }
                    draftNotice = L10n.text("This workout is already saved in History.")
                }
                return
            }
        } catch {
            draftErrorMessage = L10n.text("Could not check the saved workout. Try again.")
            return
        }

        await loadProfilePreferences()
        sessionID = pendingDraft.id
        startedAt = pendingDraft.startedAt
        sessionName = pendingDraft.name
        sessionNotes = pendingDraft.notes
        autoAdjustPendingSets = pendingDraft.autoAdjustPendingSets ?? false
        sessionFocus = pendingDraft.focus
        sessionRoutine = pendingDraft.routine
        rotationRPECap = pendingDraft.rotationRPECap
        rotationCap = pendingDraft.rotationCap
        workoutDose = pendingDraft.dose
        setsBeforeShortening = pendingDraft.setsBeforeShortening
        startsFromRotationHistory = pendingDraft.startsFromRotationHistory ?? false
        effortScale = pendingDraft.effortScale
        pairNotice = pendingDraft.pairNotice
        pairs = pendingDraft.pairs ?? pendingDraft.routine?.pairs ?? []
        exercises = pendingDraft.exercises
        recommendationLog = pendingDraft.recommendationLog
        dropRecommendationLogIfNotAllowed()
        reconcilePairs()
        if let timer = pendingDraft.rest,
           let exercise = exercises.first(where: { $0.id == timer.exerciseID }),
           exercise.sets.contains(where: { $0.id == timer.setID && $0.isDone }),
           timer.pairSuggestion == nil || pairs.contains(where: { $0.contains(exercise.exercise.id) }) {
            rest.restore(timer, for: exercise)
        }
        self.pendingDraft = nil
        draftErrorMessage = nil
    }

    public func retryDraftAccess() {
        if isSessionActive {
            saveDraft()
        } else if isDraftUnreadable {
            readSavedDraft()
        }
    }

    var draft: WorkoutDraft? {
        guard let sessionID, let startedAt else { return nil }
        return WorkoutDraft(
            id: sessionID, startedAt: startedAt, name: sessionName, notes: sessionNotes, focus: sessionFocus,
            routine: sessionRoutine, effortScale: effortScale, exercises: exercises, rest: rest.draft,
            rotationRPECap: rotationRPECap, startsFromRotationHistory: startsFromRotationHistory ? true : nil,
            rotationCap: rotationCap, autoAdjustPendingSets: autoAdjustPendingSets, dose: workoutDose,
            setsBeforeShortening: setsBeforeShortening, pairs: pairs, pairNotice: pairNotice,
            recommendationLog: recommendationLog
        )
    }

    private func readSavedDraft() {
        do {
            pendingDraft = try draftStore?.readDraft().map { try JSONDecoder().decode(WorkoutDraft.self, from: $0) }
            if let pendingDraft, !pendingDraft.isSupported {
                self.pendingDraft = nil
                isDraftUnreadable = true
            } else {
                isDraftUnreadable = false
            }
        } catch {
            pendingDraft = nil
            isDraftUnreadable = true
        }
        draftErrorMessage = isDraftUnreadable ? L10n.text("Could not open the saved workout.") : nil
    }
    func saveDraft() {
        guard let draftStore, !isPreparingSession, !isRecoveringDraft, !isSavingSession, let draft else { return }
        do {
            try draftStore.writeDraft(JSONEncoder().encode(draft))
            draftErrorMessage = nil
        } catch {
            draftErrorMessage = L10n.text("Could not save the draft. Keep the app open and try again.")
        }
    }

    private func clearStoredDraft() -> Bool {
        do {
            try draftStore?.writeDraft(nil)
            pendingDraft = nil
            isDraftUnreadable = false
            draftErrorMessage = nil
            return true
        } catch {
            draftErrorMessage = L10n.text("Could not remove the saved workout draft. Try again.")
            return false
        }
    }

    func recentSessions(now: Date) async -> [StrengthSession] {
        do {
            return try await workouts.sessions(from: now.addingTimeInterval(-Self.historyWindow), to: now)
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
