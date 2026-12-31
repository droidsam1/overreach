import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

extension WorkoutModel {
    public func load() async {
        do {
            catalog = try await exerciseRepository.allExercises()
        } catch {
            failure = .loadExercises
        }
        await loadProfilePreferences()
    }

    func loadProfilePreferences() async {
        guard let profile = try? await profiles?.profile() else { return }
        recommendationProfile = profile
        dropRecommendationLogIfNotAllowed()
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
        guard let profiles else {
            applyEffortScale(scale)
            return
        }
        do {
            try await profiles.updateProfile { $0.effortScale = scale }
        } catch {
            failedEffortScale = scale
            effortSaveError = L10n.text("Could not save your choice. Try again.")
            return
        }
        failedEffortScale = nil
        effortSaveError = nil
        applyEffortScale(scale)
    }

    public func retryEffortSave() async {
        if let scale = failedEffortScale { await setEffortScale(scale) }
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
        autoAdjustPendingSets = recommendationProfile.autoAdjustsNextSet
        sessionFocus = routine?.focus
        sessionRoutine = routine
        pairNotice = nil
        pairs = routine?.pairs ?? []
        rotationRPECap = nil
        rotationCap = nil
        cycleOption = nil
        usesLightLoad = false
        startsFromRotationHistory = false
        workoutDose = nil
        setsBeforeShortening = nil
        exercises = []
        failure = nil
        draftNotice = nil
        sessionID = UUID()
        let now = clock()
        startedAt = now
        trace(.workoutStart, .succeeded)
        recommendationLog = recommendationProfile.keepsRecommendationLog(startedAt: now)
            ? RecommendationLog(automaticAtStart: autoAdjustPendingSets) : nil
    }

    private var canPrepareRoutine: Bool {
        !isSessionActive && !needsDraftRecovery && !isSavingSession && !isPreparingSession && routinePreview == nil
    }

    /// Prefills the routine, offering an explicit choice when a scoped version or a break follow-up is available.
    public func start(
        _ routine: Routine, rotationRPECap: Double? = nil, startsFromRotationHistory: Bool = false,
        rotationCap: RotationAdjustment.Outcome? = nil, returnAfterBreakDays: Int? = nil,
        offerLightChoice: Bool = false
    ) async {
        guard canPrepareRoutine else { return }
        isPreparingSession = true
        await load()
        let now = clock()
        preparedCycleOption = await chosenCycleOption(for: routine, now: now)
        let sessions = await recentSessions(now: now)
        let cap = rotationCap?.maximumRPE ?? rotationRPECap
        let dose = adaptedDose(for: routine, returnAfterBreakDays: returnAfterBreakDays,
                               offerLightChoice: offerLightChoice)
        // A planned variant is offered against the base routine (ADR-0064); everything else keeps the week's dose.
        let originalDose: WorkoutDose = if case .variant = dose { .original } else { currentDose }
        let original = await prepareRoutine(routine, dose: originalDose, cap: cap, sessions: sessions, now: now)
        if offerLightChoice, dose == nil, !currentDose.isReduced {
            let lightCap = min(cap ?? 6, 6)
            let light = await prepareRoutine(routine, dose: originalDose,
                                             cap: lightCap, sessions: sessions, now: now, scaleLightLoad: true)
            if !original.isEmpty, !light.isEmpty {
                routinePreview = RoutinePreview(
                    reason: L10n.text("Today suggests light effort. Compare the targets before choosing how to start."),
                    isLightChoice: true, adaptedCap: lightCap,
                    original: original.map { RoutinePreview.row(for: $0, format: format) },
                    adapted: light.map { RoutinePreview.row(for: $0, format: format) },
                    routine: routine, originalDrafts: original, adaptedDrafts: light,
                    adjustment: originalDose, originalDose: originalDose,
                    rotationRPECap: cap, rotationCap: rotationCap,
                    startsFromRotationHistory: startsFromRotationHistory
                )
                isPreparingSession = false
                return
            }
        }
        if let dose, let reason = dose.reason {
            let adapted = await prepareRoutine(routine, dose: dose, cap: cap, sessions: sessions, now: now)
            if !adapted.isEmpty {
                routinePreview = RoutinePreview(
                    reason: reason, original: original.map { RoutinePreview.row(for: $0, format: format) },
                    adapted: previewRows(drafts: adapted, routine: routine, dose: dose),
                    routine: routine, originalDrafts: original, adaptedDrafts: adapted,
                    adjustment: dose, originalDose: originalDose, rotationRPECap: cap, rotationCap: rotationCap,
                    startsFromRotationHistory: startsFromRotationHistory
                )
                isPreparingSession = false
                return
            }
        }
        beginPreparedRoutine(
            routine, drafts: original, dose: originalDose,
            rotation: .init(cap: cap, usesLightLoad: false, outcome: rotationCap,
                            fromHistory: startsFromRotationHistory)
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
            dose: adapted ? preview.adjustment : preview.originalDose,
            rotation: .init(cap: adapted ? (preview.adaptedCap ?? preview.rotationRPECap) : preview.rotationRPECap,
                            usesLightLoad: adapted && preview.isLightChoice, outcome: preview.rotationCap,
                            fromHistory: preview.startsFromRotationHistory)
        )
    }

    private func adaptedDose(
        for routine: Routine, returnAfterBreakDays: Int?, offerLightChoice: Bool
    ) -> WorkoutDose? {
        guard routine.effectiveKind == .strength else { return nil }
        let allowTrial = deloadPlan == nil && returnAfterBreakDays == nil && !offerLightChoice
        if let variant = AdaptedRoutineTargets.variant(in: plannedWeek?.adjustment, routineID: routine.id,
                                                       allowVolumeTrial: allowTrial) {
            return .variant(variant)
        }
        // The caller's days can be stale: never offer the return session over a week that already reduces.
        guard !currentDose.isReduced else { return nil }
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
        let usesLightLoad: Bool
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
        self.usesLightLoad = rotation.usesLightLoad
        self.startsFromRotationHistory = rotation.fromHistory
        workoutDose = dose
        cycleOption = preparedCycleOption
        exercises = drafts
        reconcilePairs()
        failure = preparationFailure
        isPreparingSession = false
        saveDraft()
    }

    private func prepareRoutine(
        _ routine: Routine, dose: WorkoutDose, cap: Double?, sessions: [StrengthSession], now: Date,
        scaleLightLoad: Bool = false
    ) async -> [DraftExercise] {
        var drafts: [DraftExercise] = []
        for id in routine.exerciseIDs {
            guard dose.exerciseOverride(for: id)?.omitted != true,
                  let exercise = catalog.first(where: { $0.id == id })
            else { continue }
            let context = Preparation(routine: routine, focus: routine.focus, dose: dose, cap: cap,
                                      primed: Self.isPrimed(exercise, after: drafts), scaleLightLoad: scaleLightLoad,
                                      cycleOption: preparedCycleOption)
            drafts.append(await prepare(exercise, id: UUID(), context: context, sessions: sessions, now: now))
        }
        return drafts
    }
}
