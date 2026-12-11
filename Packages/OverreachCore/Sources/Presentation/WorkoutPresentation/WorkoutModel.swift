import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// A set being logged. Prefilled from the progression target; `isDone` marks it as performed.
public struct DraftSet: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var weightKg: Double?
    public var reps: Int?
    public var rpe: Double?
    public var durationSeconds: Double? {
        didSet { if durationSeconds != oldValue && !isDone { hasManualTarget = true } }
    }
    public var distanceMeters: Double? {
        didSet { if distanceMeters != oldValue && !isDone { hasManualTarget = true } }
    }
    public var isDone: Bool
    /// A suggested warm-up set: saved as a warm-up, so it never counts for progress or volume.
    public let isWarmUp: Bool
    public var isSkipped: Bool?
    var completedAt: Date?
    var prescriptionIndex: Int?
    var completionOrder: Int?
    var effortWasEntered: Bool?
    var effortAdjustedTarget: PlannedSet?
    var dismissedAdjustmentSource: UUID?
    var adjustmentReason: String?
    var automaticTarget: PlannedSet?
    var automaticIncrease: Bool?
    var hasManualTarget: Bool?

    public mutating func editWeight(_ value: Double?) {
        guard weightKg != value else { return }
        weightKg = value
        if !isDone { hasManualTarget = true }
    }

    public mutating func editReps(_ value: Int?) {
        guard reps != value else { return }
        reps = value
        if !isDone { hasManualTarget = true }
    }

    public init(
        id: UUID = UUID(), weightKg: Double?, reps: Int?, rpe: Double? = nil, isDone: Bool = false,
        isWarmUp: Bool = false, durationSeconds: Double? = nil, distanceMeters: Double? = nil
    ) {
        self.id = id
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.isDone = isDone
        self.isWarmUp = isWarmUp
    }
}

/// An exercise in the session being logged, with the engine's target and status for context.
public struct DraftExercise: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let exercise: Exercise
    public var target: ExerciseTarget
    public var status: ExerciseStatus
    public var sets: [DraftSet]
    /// Focus used for this exercise (declared, from the session, or inferred from its recent sets).
    public var focus: TrainingFocus?
    public var isFocusInferred: Bool
    /// Suggested rest between working sets for the focus, in seconds.
    public var restSeconds: ClosedRange<Int>
    var prescribedRestSeconds: Int?
    /// Stored settings behind the target (`nil` = defaults), to notice when they change.
    var appliedSettings: ProgressionSettings?
    /// Scheme behind the target, for the numbers in its explanation.
    var scheme: ProgressionScheme
    /// The athlete's notes on this exercise (pain, technique, machine settings). Saved trimmed; empty = none.
    public var notes = ""
    /// Warm-up sets suggested for today's target, whether or not they were added.
    var warmUpPlan: [WarmUpSet] = []
    /// Its muscles were already worked earlier in the session, so the warm-up is shorter.
    var isPrimed = false
    /// The numbers behind the status, to explain it.
    var stallFacts: StallFacts?
    /// How effort is shown in the target and its reasons.
    var effortScale = EffortScale.rpe
    /// Sets and reps come from the routine (a plan's prescription), not from the exercise's own settings.
    public var isPrescribedByRoutine = false
    /// Progressions offered after the first logged session; optional so drafts saved before them still load.
    var firstProgressionChoices: [FirstProgression.Choice]?
    var setsBeforeProgressionChoice: [DraftSet]?
    /// The working sets of the latest saved session with this exercise; optional so older drafts still load.
    var lastTime: LastTimeSets?
    /// A non-nil value records that the athlete changed the target to fit their equipment.
    var unavailableSetIndices: [Int]?
    var differentEquipment: Bool?
    var isReducedDay: Bool?

    public var usesNonComparableWeight: Bool { differentEquipment == true }

    public var canUseNonComparableWeight: Bool {
        exercise.equipment == .machine || exercise.equipment == .cable
    }

    public var canAdjustLoad: Bool {
        target.sets.enumerated().contains { index, set in
            set.weightKg != nil && !isCompletedWorkingSet(at: index)
        }
    }

    func isCompletedWorkingSet(at index: Int) -> Bool {
        workingSet(forPrescriptionAt: index)?.isDone == true
    }

    private func workingSet(forPrescriptionAt index: Int) -> DraftSet? {
        let working = workingSets
        if working.contains(where: { $0.prescriptionIndex != nil }) {
            return working.first { $0.prescriptionIndex == index }
        }
        return index < working.count ? working[index] : nil
    }

    var recordedEquipmentTarget: RecordedExerciseTarget? {
        guard let unavailableSetIndices else { return nil }
        return RecordedExerciseTarget(
            sets: target.sets.map { .init(weightKg: $0.weightKg, reps: $0.reps, targetRPE: $0.targetRPE) },
            unavailableSetIndices: unavailableSetIndices, differentEquipment: differentEquipment ?? false
        )
    }

    var effectiveTarget: ExerciseTarget {
        let sets = target.sets.enumerated().map { index, target in
            workingSet(forPrescriptionAt: index)?.effortAdjustedTarget ?? target
        }
        return ExerciseTarget(sets: sets, reasons: target.reasons)
    }

    var recordedStrengthTarget: RecordedExerciseTarget? {
        guard !target.sets.isEmpty, workingSets.contains(where: { $0.prescriptionIndex != nil }) else { return nil }
        let effective = effectiveTarget
        var recorded = RecordedExerciseTarget(
            sets: effective.sets.map(\.recorded), unavailableSetIndices: unavailableSetIndices ?? [],
            differentEquipment: differentEquipment ?? false
        )
        recorded.performedSetIDs = Dictionary(workingSets.compactMap { set in
            guard set.isDone, let index = set.prescriptionIndex else { return nil }
            return (index, set.id)
        }, uniquingKeysWith: { first, _ in first })
        recorded.startingSets = effective.sets == target.sets ? nil : target.sets.map(\.recorded)
        recorded.isReducedDay = isReducedDay
        return recorded
    }

    /// Keep a completed set's original prescription and update prefilled values in untouched fields.
    mutating func applyEquipmentTarget(_ replacement: ExerciseTarget, confirmsLoad: Bool = false) {
        let original = target.sets
        let workingIndices = sets.indices.filter { !sets[$0].isWarmUp }
        let hasStablePositions = workingIndices.contains { sets[$0].prescriptionIndex != nil }
        var unavailable = Set(unavailableSetIndices ?? [])
        var updated = original
        for index in original.indices {
            let previous = original[index]
            let candidate = index < replacement.sets.count ? replacement.sets[index] : previous
            let position = hasStablePositions ? workingIndices.first { sets[$0].prescriptionIndex == index }
                : (index < workingIndices.count ? workingIndices[index] : nil)
            if let position {
                if sets[position].isDone {
                    updated[index] = previous
                    if (sets[position].weightKg ?? 0) < (previous.weightKg ?? 0) - 0.001 {
                        unavailable.insert(index)
                    }
                    continue
                }
                let active = sets[position].effortAdjustedTarget ?? previous
                if sets[position].weightKg == active.weightKg { sets[position].weightKg = candidate.weightKg }
                if sets[position].reps == active.reps { sets[position].reps = candidate.reps }
                sets[position].effortAdjustedTarget = nil
                sets[position].dismissedAdjustmentSource = nil
                sets[position].adjustmentReason = nil
                if confirmsLoad { sets[position].hasManualTarget = true }
            }
            updated[index] = candidate
            if confirmsLoad || candidate.weightKg != previous.weightKg {
                unavailable.remove(index)
            } else {
                unavailable.insert(index)
            }
        }
        target = ExerciseTarget(sets: updated, reasons: replacement.reasons)
        unavailableSetIndices = unavailable.sorted()
        firstProgressionChoices = nil
    }

    /// 1-based position of a set among the sets of its kind (warm-ups and working sets are numbered apart).
    public func number(of setID: DraftSet.ID) -> Int {
        guard let set = sets.first(where: { $0.id == setID }) else { return 1 }
        return (sets.filter { $0.isWarmUp == set.isWarmUp }.firstIndex { $0.id == setID } ?? 0) + 1
    }

    /// The sets that count: everything except warm-ups.
    public var workingSets: [DraftSet] { sets.filter { !$0.isWarmUp } }

    public var isComplete: Bool {
        !sets.isEmpty && sets.allSatisfy { $0.isDone || $0.isSkipped == true }
    }

    /// One line for the compact card shown while the exercise is dragged to a new place.
    public var collapsedSummary: String { L10n.format("Sets: {1}", workingSets.count) }

    /// Whether the suggested warm-up can be added whole: there is one and no warm-up set was logged yet.
    public var canAddWarmUp: Bool { !warmUpPlan.isEmpty && !sets.contains(where: \.isWarmUp) }

    /// Label of the warm-up button under the sets: the suggested warm-up first, then one set at a time.
    public var addWarmUpTitle: String {
        canAddWarmUp
            ? L10n.text("Add suggested warm-up")
            : L10n.text("Add warm-up set")
    }

    /// One more warm-up set, placed after the last warm-up so working sets stay together. It copies the last
    /// warm-up, or the first suggested one, or the first working set when nothing is suggested (bodyweight).
    mutating func addWarmUpSet() {
        let lastWarmUp = sets.lastIndex(where: \.isWarmUp)
        let template = lastWarmUp.map { (weightKg: sets[$0].weightKg, reps: sets[$0].reps) }
            ?? warmUpPlan.first.map { (weightKg: Optional($0.weightKg), reps: Optional($0.reps)) }
            ?? workingSets.first.map { (weightKg: $0.weightKg, reps: $0.reps) }
        sets.insert(
            DraftSet(weightKg: template?.weightKg, reps: template?.reps, isWarmUp: true),
            at: lastWarmUp.map { $0 + 1 } ?? 0
        )
    }

    /// Whether "Use last time's values" would change an open working set.
    public var canUseLastTime: Bool { !setsToFillFromLastTime().isEmpty }

    /// Copies weight and reps of last time's sets, by position, into the working sets not yet done. Effort stays
    /// as entered: it describes today's set, not a previous one.
    mutating func useLastTime() {
        guard let lastTime else { return }
        for (index, id) in setsToFillFromLastTime() {
            guard let position = sets.firstIndex(where: { $0.id == id }) else { continue }
            sets[position].editWeight(lastTime.sets[index].weightKg)
            sets[position].editReps(lastTime.sets[index].reps)
        }
    }

    /// Open working sets whose values differ from the set in the same position last time.
    private func setsToFillFromLastTime() -> [(index: Int, id: DraftSet.ID)] {
        guard let lastTime else { return [] }
        return workingSets.enumerated().compactMap { index, set in
            guard !set.isDone, index < lastTime.sets.count else { return nil }
            let last = lastTime.sets[index]
            return set.weightKg != last.weightKg || set.reps != last.reps ? (index, set.id) : nil
        }
    }
}

/// What the logger shows about an exercise's target: one-line summary plus the reasons behind it.
public struct EquipmentTargetPreview: Hashable, Sendable {
    public let sets: String
    public let changesDemand: Bool
}

public struct TargetSummary: Hashable, Sendable {
    /// "Target: 62.5 kg × 8/8/8 @ RPE 8"
    public let targetLine: String
    /// "Hypertrophy (detected) · rest 1:30–2:00"
    public let focusLine: String
    /// "Last time (12 Nov): 60 kg × 8/8/7 @ RPE 8", or a clear empty state without saved sets.
    public let lastTimeLine: String
    /// "Progressing", "Stalled", …; `nil` without enough history.
    public let status: String?
    public let isStalled: Bool
    /// Why the status is what it is, with the numbers and the evidence level; `nil` without enough history.
    public let statusExplanation: String?
    /// What to do today and why, with its evidence level, e.g.
    /// "Today: go up to 62.5 kg. Last time you completed every rep. (strong evidence)".
    public let reasons: [String]
    /// Ordered suggestions when stalled, numbered: "1. Use smaller jumps (1.25 kg). (moderate evidence)".
    public let stallSuggestions: [String]
    /// "Learn more" about the reasons and suggestions above (ADR-0030); often empty.
    public let readings: [Reading]
}

extension DraftExercise {
    public var name: String { exercise.displayName }

    var restPrescription: RestPrescription {
        RestPrescription.resolve(focus: focus, profile: exercise.effectiveProgressionProfile,
                                 explicitRest: prescribedRestSeconds)
    }

    /// Focus declared for this exercise (remembered in its progression settings); `nil` = follow the session.
    public var declaredFocus: TrainingFocus? { appliedSettings?.focus }

    public var summary: TargetSummary { summary(format: Format()) }

    public var progressionOffer: ProgressionOffer? { progressionOffer(format: Format()) }

    func progressionOffer(format: Format) -> ProgressionOffer? {
        guard let choices = firstProgressionChoices, !choices.isEmpty, sets == setsBeforeProgressionChoice else {
            return nil
        }
        return ProgressionOffer.make(baseline: target, choices: choices,
                                     effortScale: effortScale, format: format)
    }

    public func summary(format: Format) -> TargetSummary {
        let rest = if let prescribedRestSeconds {
            L10n.format("rest {1}", format.minutesAndSeconds(prescribedRestSeconds))
        } else {
            L10n.format("default rest {1}", format.minutesAndSeconds(restPrescription.seconds))
        }
        var focusLine: String
        if let focus {
            focusLine = focus.displayName + (isFocusInferred ? " " + L10n.text("(detected)") : "") + " · " + rest
        } else {
            focusLine = rest.prefix(1).uppercased() + rest.dropFirst()
        }
        if isPrescribedByRoutine {
            focusLine += " · " + L10n.text("sets and reps from the routine")
        }

        let targetLine: String
        if let first = target.sets.first, target.sets.contains(where: { $0.weightKg != first.weightKg }) {
            targetLine = L10n.format(
                "Target: {1}{2} @ {3}", "", format.groupedSets(target.sets),
                effortScale.text(rpe: first.targetRPE, format: format)
            )
        } else if let first = target.sets.first {
            let weight = first.weightKg.map { format.weight($0) + " × " } ?? ""
            let reps = target.sets.map { String($0.reps) }.joined(separator: "/")
            targetLine = L10n.format(
                "Target: {1}{2} @ {3}", weight, reps, effortScale.text(rpe: first.targetRPE, format: format)
            )
        } else {
            targetLine = L10n.text("Target:") + " –"
        }

        var suggestions: [String] = []
        var evidence = target.reasons.map(\.evidence)
        if case let .stalled(list) = status {
            evidence += list.map(\.evidence)
            suggestions = list.enumerated().map { index, suggestion in
                "\(index + 1). \(suggestion.text(format: format)) (\(suggestion.evidence.level.displayName))"
            }
        }
        var reasons = target.reasons.map { reason in
            let context = ReasonContext(target: target, scheme: scheme, format: format, effortScale: effortScale)
            return "\(reason.instruction(context)) (\(reason.evidence.level.displayName))"
        }
        if appliedSettings == nil, !isPrescribedByRoutine, exercise.effectiveProgressionProfile != nil {
            evidence.append(ExerciseProgressionDefaults.evidence)
        }
        if exercise.effectiveProgressionProfile == .unilateral {
            reasons.append(L10n.text("Record reps for each side using the same target."))
        }
        if let warmUp = warmUpReason {
            reasons.append(warmUp)
        }
        let lastTimeLine = lastTime.map { last in
            L10n.format(
                "Last time ({1}): {2}",
                last.date.formatted(.dateTime.day().month(.abbreviated).locale(format.locale)),
                last.text(effortScale: effortScale, format: format)
            )
        } ?? L10n.text("Last time: no sets logged yet")
        return TargetSummary(
            targetLine: targetLine,
            focusLine: focusLine,
            lastTimeLine: lastTimeLine,
            status: status.text,
            isStalled: status.isStalled,
            statusExplanation: statusExplanation(format: format),
            reasons: reasons,
            stallSuggestions: suggestions,
            readings: FurtherReading.readings(for: evidence)
        )
    }

    /// "Stalled: your best estimated 1RM in the last 3 sessions (102 kg) does not beat the 6 before (103 kg)…".
    private func statusExplanation(format: Format) -> String? {
        guard let facts = stallFacts, status != .notEnoughData else { return nil }
        let recent = format.weight((facts.recentBestKg * 10).rounded() / 10)
        let previous = format.weight((facts.previousBestKg * 10).rounded() / 10)
        var text: String
        switch status {
        case .progressing:
            text = L10n.format(
                "Progressing: your best estimated 1RM in the last {1} sessions ({2}) beats the {3} before ({4}).",
                facts.recentSessions, recent, facts.previousSessions, previous
            )
        case .holding:
            text = L10n.format(
                "Holding: your best estimated 1RM in the last {1} sessions ({2}) does not beat the {3} before ({4}), "
                    + "but you are meeting your targets, so keep going.",
                facts.recentSessions, recent, facts.previousSessions, previous
            )
        case .stalled:
            text = L10n.format(
                "Stalled: your best estimated 1RM in the last {1} sessions ({2}) does not beat the {3} before ({4}), "
                    + "and you missed the target in {5} of them.",
                facts.recentSessions, recent, facts.previousSessions, previous, facts.misses
            )
            if let shortfall = facts.lastShortfall, shortfall > 0 {
                text += " " + (shortfall == 1
                    ? L10n.text("Last time you were 1 rep short.")
                    : L10n.format("Last time you were {1} reps short.", shortfall))
            }
        case .notEnoughData:
            return nil
        }
        return text + " (\(ProgressionEvidence.stallHeuristics.level.displayName))"
    }

    /// Why the warm-up sets are there, when there are any.
    private var warmUpReason: String? {
        let warmUps = sets.filter(\.isWarmUp)
        guard !warmUps.isEmpty else { return nil }
        let count = warmUps.count
        let level = WarmUpEvidence.specific.level.displayName
        if isPrimed {
            return L10n.format(
                "Warm-up: one set close to today's load, because these muscles are already warm from earlier "
                    + "exercises. ({1})",
                level
            )
        }
        return L10n.format(
            "Warm-up: {1} sets with few reps, from light to close to today's load, so the work sets start ready but "
                + "fresh. They do not count for progress. ({2})",
            count, level
        )
    }
}

/// The live session logger (phase 1). Targets come from the progression engine; only completed sets are saved.
@MainActor
@Observable
public final class WorkoutModel {
    public private(set) var catalog: [Exercise] = []
    public private(set) var priorityStrengthLifts: Set<UUID> = []
    /// Start time of the session in progress; `nil` when no session is open.
    public private(set) var startedAt: Date?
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
    public private(set) var sessionFocus: TrainingFocus? {
        didSet { saveDraft() }
    }
    /// The routine the session was started from: its prescriptions set sets and reps, and the saved session
    /// remembers it so the plan knows which session comes next.
    public private(set) var sessionRoutine: Routine?
    private var rotationRPECap: Double?
    private var rotationCap: RotationAdjustment.Outcome?
    private var startsFromRotationHistory = false
    private var workoutDose: WorkoutDose?
    var setsBeforeShortening: ShorterSessionUndo? {
        didSet { saveDraft() }
    }
    public var canUndoShortening: Bool { setsBeforeShortening != nil }
    public private(set) var routinePreview: RoutinePreview?
    public var routineAdaptationNotice: String? { workoutDose?.reason }
    /// Exercises of the session in progress. Views bind to it directly (`$model.exercises`).
    public internal(set) var pairNotice: String?
    public internal(set) var pairs: [ExercisePair] = [] {
        didSet { saveDraft() }
    }
    public var exercises: [DraftExercise] = [] {
        didSet { saveDraft() }
    }
    private enum Failure {
        case loadExercises, saveFocus, saveSession, loadHistory
    }

    private var failure: Failure?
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
    public private(set) var isSavingProgression = false
    public private(set) var progressionSaveError: String?
    /// The summary of the session just finished; set it to `nil` to dismiss it.
    public var summary: SessionReport?
    /// The rest between sets.
    public let rest: RestTimerModel

    public var isSessionActive: Bool { startedAt != nil }
    public private(set) var isPreparingSession = false
    public private(set) var isSavingSession = false
    public private(set) var isRecoveringDraft = false
    public private(set) var draftErrorMessage: String?
    public private(set) var draftNotice: String?
    public var needsDraftRecovery: Bool { pendingDraft != nil || isDraftUnreadable }
    public var recoverableWorkoutName: String? { pendingDraft?.name }
    public var recoverableWorkoutStart: Date? { pendingDraft?.startedAt }
    public var canResumeWorkout: Bool { pendingDraft != nil }

    private var sessionID: UUID?
    private var pendingDraft: WorkoutDraft?
    private var isDraftUnreadable = false

    /// How effort is logged and shown (Settings for the athlete; changed from the logging guide).
    public private(set) var effortScale = EffortScale.rpe
    public private(set) var weightUnit = WeightUnit.kilograms
    private var format: Format { Format(weightUnit: weightUnit) }
    /// The plan of an accepted deload week covering today (ADR-0027): targets are reduced while it lasts.
    public private(set) var deloadPlan: DeloadPlan?
    /// The plan's adjustment for this week of the running block; a deload wins over it.
    private var plannedWeek: (week: Int, adjustment: TrainingBlock.WeekAdjustment)?
    /// "Deload week: targets have fewer sets and less load until Sunday 23 November."
    public var deloadNotice: String? {
        guard (isSessionActive ? sessionDose.deload : deloadPlan) != nil else { return nil }
        return L10n.text("Deload week: today's targets have fewer sets, less load and easier efforts.")
    }
    private var currentDose: WorkoutDose {
        if let deloadPlan { return .reactiveDeload(stressAware: deloadPlan == .stressAware) }
        if let plannedWeek { return .plannedWeek(plannedWeek.week, plannedWeek.adjustment) }
        return .original
    }

    private var sessionDose: WorkoutDose { workoutDose ?? currentDose }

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
    private let exerciseRepository: any ExerciseRepository
    private let progression: any ProgressionSettingsRepository
    private let backup: (any BackupService)?
    private let health: (any HealthWorkoutWriter)?
    private let profiles: (any ProfileRepository)?
    private var strengthMaintenance: StrengthMaintenanceIntent?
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

    public func load() async {
        do {
            catalog = try await exerciseRepository.allExercises()
        } catch {
            failure = .loadExercises
        }
        await loadProfilePreferences()
    }

    private func loadProfilePreferences() async {
        guard let profile = try? await profiles?.profile() else { return }
        strengthMaintenance = profile.strengthMaintenance
        priorityStrengthLifts = profile.goal?.kind == .strength ? Set(profile.goal?.priorityLifts ?? []) : []
        applyEffortScale(profile.effortScale)
        weightUnit = profile.weightUnit
        let today = CalendarDay(clock())
        deloadPlan = RecoveryHistory.deloadInProgress(profile, on: today).map {
            $0.forLifeStress == true ? DeloadPlan.stressAware : DeloadPlan.standard
        }
        plannedWeek = PlanWeekAdjustment.current(blocks: profile.declaredBlocks, today: today)
    }

    private func applyEffortScale(_ scale: EffortScale) {
        guard scale != effortScale else { return }
        effortScale = scale
        exercises = exercises.map { exercise in
            var updated = exercise
            updated.effortScale = scale
            return updated
        }
    }

    /// Logs effort as RPE or reps in reserve from now on (stored in the profile; sets keep storing RPE).
    public func setEffortScale(_ scale: EffortScale) async {
        guard scale != effortScale else { return }
        applyEffortScale(scale)
        guard let profiles, var profile = try? await profiles.profile() else { return }
        profile.effortScale = scale
        try? await profiles.save(profile)
    }

    public func start(name: String = L10n.text("Workout")) {
        guard canPrepareRoutine else { return }
        beginSession(name: name)
        workoutDose = currentDose
        saveDraft()
    }

    private func beginSession(name: String, routine: Routine? = nil) {
        sessionName = name
        sessionNotes = ""
        autoAdjustPendingSets = false
        sessionFocus = routine?.focus
        sessionRoutine = routine
        pairNotice = nil
        pairs = routine?.pairs ?? []
        rotationRPECap = nil
        rotationCap = nil
        startsFromRotationHistory = false
        workoutDose = nil
        setsBeforeShortening = nil
        exercises = []
        failure = nil
        draftNotice = nil
        sessionID = UUID()
        startedAt = clock()
    }

    private var canPrepareRoutine: Bool {
        !isSessionActive && !needsDraftRecovery && !isSavingSession && !isPreparingSession && routinePreview == nil
    }

    /// Prefills the routine, offering an explicit choice when a scoped version or a break follow-up is available.
    public func start(
        _ routine: Routine, rotationRPECap: Double? = nil, startsFromRotationHistory: Bool = false,
        rotationCap: RotationAdjustment.Outcome? = nil, returnAfterBreakDays: Int? = nil
    ) async {
        guard canPrepareRoutine else { return }
        isPreparingSession = true
        await load()
        let now = clock()
        let sessions = await recentSessions(now: now)
        let cap = rotationCap?.maximumRPE ?? rotationRPECap
        let dose = adaptedDose(for: routine, returnAfterBreakDays: returnAfterBreakDays)
        let original = await prepareRoutine(routine, dose: dose == nil ? currentDose : .original,
                                            cap: cap, sessions: sessions, now: now)
        if let dose, let reason = dose.reason {
            let adapted = await prepareRoutine(routine, dose: dose, cap: cap, sessions: sessions, now: now)
            if !adapted.isEmpty {
                routinePreview = RoutinePreview(
                    reason: reason, original: original.map { RoutinePreview.row(for: $0, format: format) },
                    adapted: previewRows(drafts: adapted, routine: routine, dose: dose),
                    routine: routine, originalDrafts: original, adaptedDrafts: adapted,
                    adjustment: dose, rotationRPECap: cap, rotationCap: rotationCap,
                    startsFromRotationHistory: startsFromRotationHistory
                )
                isPreparingSession = false
                return
            }
        }
        beginPreparedRoutine(
            routine, drafts: original, dose: dose == nil ? currentDose : .original,
            rotation: .init(cap: cap, outcome: rotationCap, fromHistory: startsFromRotationHistory)
        )
    }

    public func cancelRoutinePreview() {
        routinePreview = nil
    }

    public func startPreviewedRoutine(adapted: Bool) {
        guard let preview = routinePreview, !isSessionActive, !needsDraftRecovery, !isPreparingSession else { return }
        routinePreview = nil
        beginPreparedRoutine(
            preview.routine, drafts: adapted ? preview.adaptedDrafts : preview.originalDrafts,
            dose: adapted ? preview.adjustment : .original,
            rotation: .init(cap: preview.rotationRPECap, outcome: preview.rotationCap,
                            fromHistory: preview.startsFromRotationHistory)
        )
    }

    private func adaptedDose(for routine: Routine, returnAfterBreakDays: Int?) -> WorkoutDose? {
        guard routine.effectiveKind == .strength else { return nil }
        if let variant = AdaptedRoutineTargets.variant(in: plannedWeek?.adjustment, routineID: routine.id) {
            return .variant(variant)
        }
        return returnAfterBreakDays.map { .returnAfterBreak(daysOff: $0) }
    }

    private func previewRows(
        drafts: [DraftExercise], routine: Routine, dose: WorkoutDose
    ) -> [RoutinePreview.ExerciseRow] {
        let rows = Dictionary(uniqueKeysWithValues: drafts.map { draft in
            (draft.exercise.id, RoutinePreview.row(for: draft, format: format))
        })
        return routine.exerciseIDs.compactMap { id in
            if let row = rows[id] { return row }
            guard dose.exerciseOverride(for: id)?.omitted == true,
                  let exercise = catalog.first(where: { $0.id == id })
            else { return nil }
            return RoutinePreview.ExerciseRow(id: id, name: exercise.displayName, sets: [L10n.text("Omitted")])
        }
    }

    private struct StartRotation {
        let cap: Double?
        let outcome: RotationAdjustment.Outcome?
        let fromHistory: Bool
    }

    private func beginPreparedRoutine(
        _ routine: Routine, drafts: [DraftExercise], dose: WorkoutDose,
        rotation: StartRotation
    ) {
        let preparationFailure = failure
        isPreparingSession = true
        beginSession(name: routine.name, routine: routine)
        self.rotationRPECap = rotation.cap
        self.rotationCap = rotation.outcome
        self.startsFromRotationHistory = rotation.fromHistory
        workoutDose = dose
        exercises = drafts
        reconcilePairs()
        failure = preparationFailure
        isPreparingSession = false
        saveDraft()
    }

    private func prepareRoutine(
        _ routine: Routine, dose: WorkoutDose, cap: Double?, sessions: [StrengthSession], now: Date
    ) async -> [DraftExercise] {
        var drafts: [DraftExercise] = []
        for id in routine.exerciseIDs {
            guard dose.exerciseOverride(for: id)?.omitted != true,
                  let exercise = catalog.first(where: { $0.id == id })
            else { continue }
            let context = Preparation(routine: routine, focus: routine.focus, dose: dose, cap: cap,
                                      primed: Self.isPrimed(exercise, after: drafts))
            drafts.append(await prepare(exercise, id: UUID(), context: context, sessions: sessions, now: now))
        }
        return drafts
    }

    /// Adds an exercise with sets prefilled from its next progression target.
    public func add(_ exercise: Exercise) async {
        guard let sessionID, !isSavingSession, !isPreparingSession else { return }
        let prepared = await prepare(exercise, id: UUID())
        guard self.sessionID == sessionID, !isSavingSession else { return }
        exercises.append(prepared)
    }

    /// Adds the catalog exercise with `exerciseID` (from `exerciseChoices`).
    public func add(exerciseID: UUID) async {
        guard let exercise = catalog.first(where: { $0.id == exerciseID }) else { return }
        await add(exercise)
    }

    /// The form to create an exercise the picker did not find, named as typed in its search.
    public func newExercise(named name: String) -> NewExerciseModel {
        NewExerciseModel(name: name, catalog: catalog, repository: exerciseRepository)
    }

    /// Adds an exercise just created with `newExercise(named:)` to the catalog and the session.
    public func addCreated(_ exercise: Exercise) async {
        if !catalog.contains(where: { $0.id == exercise.id }) { catalog.append(exercise) }
        await add(exercise)
    }

    /// Declares the session focus (`nil` = automatic) and recomputes targets that have no completed set.
    public func setSessionFocus(_ focus: TrainingFocus?) async {
        guard focus != sessionFocus else { return }
        sessionFocus = focus
        await refreshTargets()
        if focus == .strength, !pairs.isEmpty {
            pairNotice = PairingText.removed
            pairs = []
            rest.stop()
        }
    }

    /// Recomputes targets for exercises with no completed set (e.g. after changing the session focus).
    public func refreshTargets() async {
        guard let sessionID, !isSavingSession, !isPreparingSession, !canUndoShortening else { return }
        let pending = exercises.filter { $0.unavailableSetIndices == nil && !$0.sets.contains(where: \.isDone) }
        for current in pending {
            var refreshed = await prepare(current.exercise, id: current.id)
            guard self.sessionID == sessionID, !isSavingSession else { return }
            if let position = exercises.firstIndex(where: { $0.id == current.id }),
               exercises[position].sets == current.sets {
                refreshed.notes = exercises[position].notes
                exercises[position] = refreshed
            }
        }
    }

    public func targetSummary(for exercise: DraftExercise) -> TargetSummary {
        exercise.summary(format: format)
    }

    public func progressionOffer(for id: DraftExercise.ID) -> ProgressionOffer? {
        exercises.first { $0.id == id }?.progressionOffer(format: format)
    }

    public func clearProgressionSaveError() {
        progressionSaveError = nil
    }

    /// Saves the selected scheme for the lift and uses its preview for untouched drafts in this session.
    public func chooseProgression(_ option: ProgressionOffer.Option, for id: DraftExercise.ID) async -> Bool {
        guard !isSavingProgression, let current = exercises.first(where: { $0.id == id }),
              current.progressionOffer(format: format)?.options.contains(option) == true else { return false }
        isSavingProgression = true
        progressionSaveError = nil
        defer { isSavingProgression = false }
        do {
            guard try await progression.progressionSettings(for: current.exercise.id) == nil,
                  progressionOffer(for: id)?.options.contains(option) == true else {
                progressionSaveError = L10n.text("The exercise changed. Close this screen and review your sets.")
                return false
            }
            try await progression.save(option.choice.settings, for: current.exercise.id)
        } catch {
            progressionSaveError = L10n.text("Could not save the progression. Try again.")
            return false
        }
        let settings = option.choice.settings
        for index in exercises.indices where exercises[index].exercise.id == current.exercise.id {
            var draft = exercises[index]
            if draft.progressionOffer?.options.contains(option) == true {
                draft.target = option.choice.target
                draft.warmUpPlan = warmUpPlan(
                    for: draft.target, exercise: draft.exercise, settings: settings, primed: draft.isPrimed
                )
                draft.sets = Self.prefilledSets(
                    for: draft.target, warmUps: draft.warmUpPlan, settings: settings, primed: draft.isPrimed
                )
            }
            draft.appliedSettings = settings
            draft.scheme = settings.scheme
            draft.firstProgressionChoices = []
            draft.setsBeforeProgressionChoice = []
            exercises[index] = draft
        }
        await backup?.backUpIfConfigured(now: clock())
        return true
    }

    /// Declares the focus of one exercise (`nil` = follow the session) and remembers it for the exercise, like its
    /// progression settings do. Its target is recomputed; sets already done are kept.
    public func setFocus(_ focus: TrainingFocus?, of exerciseID: DraftExercise.ID) async {
        guard let exercise = exercises.first(where: { $0.id == exerciseID })?.exercise else { return }
        let defaults = ProgressionTargets.settings(for: exercise, stored: nil, weightUnit: weightUnit)
        do {
            let stored = try await progression.progressionSettings(for: exercise.id)
            guard stored?.focus != focus else { return }
            let updated = (stored ?? defaults).declaring(focus, exercise: exercise)
            // Settings equal to the defaults are not stored, so the exercise keeps following the session.
            if updated == defaults {
                try await progression.deleteProgressionSettings(for: exercise.id)
            } else {
                try await progression.save(updated, for: exercise.id)
            }
        } catch {
            failure = .saveFocus
            return
        }
        await applySettingsChanges()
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
        guard !canUndoShortening else { return }
        await loadProfilePreferences()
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
            }
            exercises[position] = refreshed
        }
        reconcilePairs()
    }

    private struct Preparation {
        let routine: Routine?
        let focus: TrainingFocus?
        let dose: WorkoutDose
        let cap: Double?
        let primed: Bool
        var isReduced: Bool { dose.isReduced || cap != nil }
    }

    private func prepare(
        _ exercise: Exercise, id: UUID, storedOverride: ProgressionSettings? = nil
    ) async -> DraftExercise {
        let now = clock()
        let earlier = exercises.prefix { $0.id != id }
        let context = Preparation(routine: sessionRoutine, focus: sessionFocus, dose: sessionDose, cap: rotationRPECap,
                                  primed: Self.isPrimed(exercise, after: earlier))
        let sessions = await recentSessions(now: now)
        return await prepare(exercise, id: id, context: context, sessions: sessions, now: now,
                             storedOverride: storedOverride)
    }

    /// Target, status, focus and rest for an exercise. The exercise's declared focus wins over the session focus.
    private func prepare(
        _ exercise: Exercise, id: UUID, context: Preparation, sessions: [StrengthSession], now: Date,
        storedOverride: ProgressionSettings? = nil
    ) async -> DraftExercise {
        let history = ExerciseExposure.history(of: exercise.id, in: sessions)
        let (stored, readSettings) = await workoutSettings(for: exercise, override: storedOverride)
        let declaredFocus = stored?.focus ?? context.focus
        let maintenanceSets = StrengthMaintenance.setsCap(
            intent: strengthMaintenance, day: CalendarDay(now), routineID: context.routine?.id,
            exerciseID: exercise.id
        )
        let resolved = RoutineExerciseTargets.resolve(
            exercise, sessions: sessions, stored: stored,
            context: .init(routine: context.routine, focus: context.focus, dose: context.dose,
                           maximumRPE: context.cap, weightUnit: weightUnit, maintenanceSets: maintenanceSets)
        )
        if resolved.performanceSets != nil {
            return performanceDraft(exercise, id: id, resolved: resolved, context: context, stored: stored,
                                    maintenanceActive: maintenanceSets != nil)
        }
        let prescription = context.routine?.prescriptionDetails(for: exercise.id)
        let prescribed = prescription?.scheme
        let settings = resolved.settings
        let inferredFocus = FocusClassifier.dominant(history.indices.suffix(3).compactMap { index in
            FocusClassifier.focus(of: history[index], previous: Array(history[..<index]))
        })
        let focus = declaredFocus ?? inferredFocus
        let fromBaseline = stored == nil && prescribed == nil
        let target = resolved.target
        let choices = fromBaseline && readSettings && !context.isReduced && maintenanceSets == nil
            ? baselineChoices(history: history, settings: settings, exercise: exercise, focus: declaredFocus) : []
        let lift = LiftStatus.assess(exerciseID: exercise.id, history: history, settings: settings, now: now)
        let primed = context.primed
        let fallbackWeightKg = history.last?.workingWeightKg
        let plan = warmUpPlan(
            for: target, exercise: exercise, settings: settings, primed: primed, fallbackWeightKg: fallbackWeightKg
        )
        let sets = Self.prefilledSets(
            for: target, warmUps: plan, settings: settings, primed: primed, fallbackWeightKg: fallbackWeightKg
        )
        return DraftExercise(
            id: id, exercise: exercise, target: target, status: lift.status, sets: sets, focus: focus,
            isFocusInferred: declaredFocus == nil && focus != nil,
            restSeconds: FocusPrescription.for(focus ?? .hypertrophy).restSeconds,
            prescribedRestSeconds: prescription?.restSeconds,
            appliedSettings: stored, scheme: settings.scheme, warmUpPlan: plan, isPrimed: primed,
            stallFacts: lift.facts,
            effortScale: effortScale,
            isPrescribedByRoutine: prescribed != nil,
            firstProgressionChoices: choices,
            setsBeforeProgressionChoice: choices.isEmpty ? [] : sets,
            lastTime: LastTimeSets.latest(of: exercise.id, in: sessions),
            isReducedDay: context.isReduced || maintenanceSets != nil
        )
    }

    private func performanceDraft(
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

    private func workoutSettings(
        for exercise: Exercise, override: ProgressionSettings?
    ) async -> (ProgressionSettings?, Bool) {
        if let override { return (override, true) }
        do {
            return (try await progression.progressionSettings(for: exercise.id), true)
        } catch {
            warnAboutTargets()
            return (nil, false)
        }
    }

    private func baselineChoices(
        history: [ExerciseExposure], settings: ProgressionSettings, exercise: Exercise, focus: TrainingFocus?
    ) -> [FirstProgression.Choice] {
        guard history.count == 1, let first = history.first else { return [] }
        return FirstProgression.choices(from: first, settings: settings, exercise: exercise, focus: focus)
    }

    private func warmUpPlan(
        for target: ExerciseTarget, exercise: Exercise, settings: ProgressionSettings, primed: Bool,
        fallbackWeightKg: Double? = nil
    ) -> [WarmUpSet] {
        guard let first = target.sets.first else { return [] }
        return WarmUpPrescription.sets(
            workingWeightKg: first.weightKg ?? fallbackWeightKg ?? 0, reps: first.reps, targetRPE: first.targetRPE,
            equipment: exercise.equipment, incrementKg: settings.incrementKg, primed: primed, weightUnit: weightUnit
        )
    }

    private static func prefilledSets(
        for target: ExerciseTarget, warmUps: [WarmUpSet], settings: ProgressionSettings, primed: Bool,
        fallbackWeightKg: Double? = nil
    ) -> [DraftSet] {
        // Main lifts and the first exercise for its muscles get the warm-up; the rest only on demand.
        let warmUpSets = settings.isMainLift || !primed ? draftSets(warmUps) : []
        return warmUpSets + target.sets.enumerated().map { index, target in
            var set = DraftSet(weightKg: target.weightKg ?? fallbackWeightKg, reps: target.reps)
            set.prescriptionIndex = index
            return set
        }
    }

    private static func draftSets(_ plan: [WarmUpSet]) -> [DraftSet] {
        plan.map { DraftSet(weightKg: $0.weightKg, reps: $0.reps, isWarmUp: true) }
    }

    /// Whether the muscles of `exercise` were worked (primary or secondary) by an exercise before `id` in the session.
    private static func isPrimed(_ exercise: Exercise, after earlier: some Sequence<DraftExercise>) -> Bool {
        let worked = earlier.reduce(into: Set<MuscleGroup>()) { worked, previous in
            worked.formUnion(previous.exercise.primaryMuscles)
            worked.formUnion(previous.exercise.secondaryMuscles)
        }
        return !exercise.primaryMuscles.isDisjoint(with: worked)
    }

    /// Adds warm-up sets before the working sets of an exercise: the suggested warm-up when none was logged yet,
    /// otherwise one more warm-up set (see `DraftExercise.addWarmUpTitle`).
    public func addWarmUp(to exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        if exercises[index].canAddWarmUp {
            exercises[index].sets.insert(contentsOf: Self.draftSets(exercises[index].warmUpPlan), at: 0)
        } else {
            exercises[index].addWarmUpSet()
        }
        pairedSetsChanged(in: exerciseID)
    }

    /// Moves exercises as a list's reorder does: `destination` is an offset in the list before the move. Sets,
    /// targets and suggested warm-ups stay as they are, so nothing typed is lost.
    public func moveExercises(from source: IndexSet, to destination: Int) {
        guard !source.isEmpty, source.allSatisfy(exercises.indices.contains),
              (0...exercises.count).contains(destination) else { return }
        let moved = source.map { exercises[$0] }
        var remaining = exercises.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moved, at: destination - source.count(in: 0..<destination))
        exercises = remaining
        reconcilePairs()
    }

    /// Whether `moveExercise(_:by:)` can move the exercise that far (e.g. -1 = one place up).
    public func canMoveExercise(_ exerciseID: DraftExercise.ID, by offset: Int) -> Bool {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return false }
        return offset != 0 && exercises.indices.contains(index + offset)
    }

    /// Moves an exercise so it ends at `index` of the session (0 = first), as a drag and drop does.
    public func moveExercise(_ exerciseID: DraftExercise.ID, toIndex index: Int) {
        guard let current = exercises.firstIndex(where: { $0.id == exerciseID }),
              exercises.indices.contains(index), index != current else { return }
        moveExercises(from: [current], to: index > current ? index + 1 : index)
    }

    /// Moves one exercise up (negative) or down (positive) in the session.
    public func moveExercise(_ exerciseID: DraftExercise.ID, by offset: Int) {
        guard canMoveExercise(exerciseID, by: offset),
              let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        let target = index + offset
        moveExercises(from: [index], to: offset > 0 ? target + 1 : target)
    }

    /// Fills the open working sets with last time's weight and reps, when the athlete asks for it.
    public func useLastTime(for exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }), exercises[index].canUseLastTime else {
            return
        }
        exercises[index].useLastTime()
    }

    public func removeExercise(_ exerciseID: DraftExercise.ID) {
        if let exercise = exercises.first(where: { $0.id == exerciseID }) {
            if let pair = pairs.first(where: { $0.contains(exercise.exercise.id) }) { unpair(pair.id) }
        }
        exercises.removeAll { $0.id == exerciseID }
        rest.stop(exerciseID: exerciseID)
    }

    /// Adds a working set copying the last working set's values.
    public func addSet(to exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        let last = exercises[index].sets.last { !$0.isWarmUp }
        exercises[index].sets.append(DraftSet(
            weightKg: last?.weightKg, reps: last?.reps,
            durationSeconds: last?.durationSeconds, distanceMeters: last?.distanceMeters
        ))
        pairedSetsChanged(in: exerciseID)
    }

    public func removeSet(_ setID: DraftSet.ID, from exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        exercises[index].sets.removeAll { $0.id == setID }
        rest.stop(setID: setID)
        pairedSetsChanged(in: exerciseID)
    }

    public func setEffort(_ rpe: Double?, for setID: DraftSet.ID, in exerciseID: DraftExercise.ID) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }) else { return }
        var set = exercises[index].sets[setIndex]
        set.rpe = rpe
        set.effortWasEntered = rpe != nil
        exercises[index].sets[setIndex] = set
        if set.isDone { autoAdjust(after: setID, in: exerciseID) }
    }

    public func nextSetAdjustment(for id: DraftExercise.ID) -> NextSetAdjustment? {
        guard let exercise = exercises.first(where: { $0.id == id }) else { return nil }
        let increment = exercise.appliedSettings?.incrementKg
            ?? ProgressionSettings.defaultIncrement(for: exercise.exercise.equipment, weightUnit: weightUnit)
        return exercise.nextSetAdjustment(
            incrementKg: increment, allowsIncrease: rotationRPECap == nil && !sessionDose.isReduced,
            format: format
        )
    }

    public func appliedNextSetAdjustment(for setID: DraftSet.ID, in id: DraftExercise.ID) -> NextSetAdjustment? {
        exercises.first(where: { $0.id == id })?.appliedAdjustment(for: setID, format: format)
    }

    private func autoAdjust(after sourceID: DraftSet.ID, in id: DraftExercise.ID) {
        guard autoAdjustPendingSets, let adjustment = nextSetAdjustment(for: id),
              adjustment.canApply, adjustment.sourceID == sourceID else { return }
        applyNextSetAdjustment(adjustment, to: id, automatically: true)
    }

    public func applyNextSetAdjustment(
        _ adjustment: NextSetAdjustment, to id: DraftExercise.ID, matching: Bool = false
    ) {
        applyNextSetAdjustment(adjustment, to: id, matching: matching, automatically: false)
    }

    private func applyNextSetAdjustment(
        _ adjustment: NextSetAdjustment, to id: DraftExercise.ID, matching: Bool = false, automatically: Bool
    ) {
        guard !isSavingSession, nextSetAdjustment(for: id) == adjustment,
              let index = exercises.firstIndex(where: { $0.id == id }),
              let proposed = adjustment.replacement else { return }
        var exercise = exercises[index]
        let positions = exercise.sets.indices.filter { position in
            let set = exercise.sets[position]
            return (!adjustment.isApplied && set.id == adjustment.setID)
                || (matching && adjustment.matchingSetIDs.contains(set.id))
        }
        for position in positions {
            var set = exercise.sets[position]
            if automatically, let base = exercise.prescription(for: set) {
                guard set.automaticTarget == nil else { continue }
                set.automaticTarget = proposed
                set.automaticIncrease = (proposed.weightKg ?? 0) > (base.weightKg ?? 0)
                    || proposed.reps > base.reps
            }
            set.weightKg = proposed.weightKg
            set.reps = proposed.reps
            set.effortAdjustedTarget = proposed
            set.adjustmentReason = adjustment.reason
            set.dismissedAdjustmentSource = adjustment.sourceID
            exercise.sets[position] = set
        }
        if !positions.isEmpty { exercises[index] = exercise }
    }

    public func keepNextSetTarget(_ adjustment: NextSetAdjustment, in id: DraftExercise.ID) {
        guard !isSavingSession, nextSetAdjustment(for: id) == adjustment, !adjustment.isApplied,
              let exercise = exercises.firstIndex(where: { $0.id == id }),
              let position = exercises[exercise].sets.firstIndex(where: { $0.id == adjustment.setID }) else { return }
        exercises[exercise].sets[position].dismissedAdjustmentSource = adjustment.sourceID
        exercises[exercise].sets[position].hasManualTarget = true
    }

    public func undoNextSetAdjustment(_ adjustment: NextSetAdjustment, in id: DraftExercise.ID) {
        guard !isSavingSession, appliedNextSetAdjustment(for: adjustment.setID, in: id) == adjustment,
              let exercise = exercises.firstIndex(where: { $0.id == id }),
              let position = exercises[exercise].sets.firstIndex(where: { $0.id == adjustment.setID }) else { return }
        var set = exercises[exercise].sets[position]
        guard let original = exercises[exercise].prescription(for: set) else { return }
        if set.weightKg == set.effortAdjustedTarget?.weightKg { set.weightKg = original.weightKg }
        if set.reps == set.effortAdjustedTarget?.reps { set.reps = original.reps }
        set.effortAdjustedTarget = nil
        set.adjustmentReason = nil
        set.hasManualTarget = true
        exercises[exercise].sets[position] = set
    }

    /// Marks a set as performed, which starts the rest (not after warm-ups), or undoes it, which stops the rest it
    /// started.
    public func setDone(_ isDone: Bool, set setID: DraftSet.ID, in exerciseID: DraftExercise.ID) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }),
              exercises[index].sets[setIndex].isDone != isDone else { return }
        var set = exercises[index].sets[setIndex]
        set.isDone = isDone
        set.isSkipped = nil
        set.completedAt = isDone ? clock() : nil
        set.completionOrder = isDone ? (exercises.flatMap(\.sets).compactMap(\.completionOrder).max() ?? 0) + 1 : nil
        exercises[index].sets[setIndex] = set
        if isDone {
            if !exercises[index].sets[setIndex].isWarmUp {
                autoAdjust(after: setID, in: exerciseID)
                if !startPairRest(after: setID, in: exercises[index]) {
                    rest.start(after: setID, of: exercises[index])
                }
            }
        } else {
            rest.stop(setID: setID)
            if let pair = pairs.first(where: { $0.contains(exercises[index].exercise.id) }) {
                refreshPairRest(pair)
            }
        }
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
        let finished = StrengthSession(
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
        isSavingSession = true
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

    private var draft: WorkoutDraft? {
        guard let sessionID, let startedAt else { return nil }
        return WorkoutDraft(
            id: sessionID, startedAt: startedAt, name: sessionName, notes: sessionNotes, focus: sessionFocus,
            routine: sessionRoutine, effortScale: effortScale, exercises: exercises, rest: rest.draft,
            rotationRPECap: rotationRPECap, startsFromRotationHistory: startsFromRotationHistory ? true : nil,
            rotationCap: rotationCap, autoAdjustPendingSets: autoAdjustPendingSets, dose: workoutDose,
            setsBeforeShortening: setsBeforeShortening, pairs: pairs, pairNotice: pairNotice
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

    private func recentSessions(now: Date) async -> [StrengthSession] {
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

    private func warnAboutTargets() {
        failure = .loadHistory
    }
}
