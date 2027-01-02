import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

extension WorkoutModel {
    struct Preparation {
        let routine: Routine?
        let focus: TrainingFocus?
        let dose: WorkoutDose
        let cap: Double?
        let primed: Bool
        var scaleLightLoad = false
        var cycleOption: CycleSessionOption?
        var isReduced: Bool { dose.isReduced || cap != nil }
    }

    func prepare(
        _ exercise: Exercise, id: UUID, storedOverride: ProgressionSettings? = nil
    ) async -> DraftExercise {
        let now = clock()
        let earlier = exercises.prefix { $0.id != id }
        // `fewerSets` belongs to the exercises it trimmed at session start, not to ones added later.
        let trimmed = exercises.first { $0.id == id }?.isReducedDay == true
        let context = Preparation(routine: sessionRoutine, focus: sessionFocus, dose: sessionDose, cap: rotationRPECap,
                                  primed: Self.isPrimed(exercise, after: earlier), scaleLightLoad: usesLightLoad,
                                  cycleOption: cycleOption == .byEffort || trimmed ? cycleOption : nil)
        let sessions = await recentSessions(now: now)
        return await prepare(exercise, id: id, context: context, sessions: sessions, now: now,
                             storedOverride: storedOverride)
    }

    /// Target, status, focus and rest for an exercise. The exercise's declared focus wins over the session focus.
    func prepare(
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
                           maximumRPE: context.cap, weightUnit: weightUnit, maintenanceSets: maintenanceSets,
                           scaleLightLoad: context.scaleLightLoad)
        )
        if resolved.performanceSets != nil {
            let draft = performanceDraft(exercise, id: id, resolved: resolved, context: context, stored: stored,
                                         maintenanceActive: maintenanceSets != nil)
            return Self.applying(context.cycleOption, to: draft)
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
        let catalogByID = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let volume = MuscleBalance.WeeklyMuscleVolume.forLift(
            exercise.id, sessions: sessions, exercises: catalogByID, now: now
        )
        let profile = try? await profiles?.profile()
        let symptomDays = await cycleLogs?.symptomDays(for: profile, through: CalendarDay(now)) ?? []
        let lift = LiftStatus.assess(
            exerciseID: exercise.id, history: history, settings: settings, now: now, weeklyFractionalSets: volume?.sets,
            allowsSetIncrease: volume?.includesReducedWork != true && !context.isReduced && maintenanceSets == nil
                && (strengthMaintenance?.contains(CalendarDay(now)) != true),
            symptomDays: symptomDays
        )
        let primed = context.primed
        let fallbackWeightKg = history.last?.workingWeightKg
        let plan = warmUpPlan(
            for: target, exercise: exercise, settings: settings, primed: primed, fallbackWeightKg: fallbackWeightKg
        )
        let sets = Self.prefilledSets(
            for: target, warmUps: plan, settings: settings, primed: primed, fallbackWeightKg: fallbackWeightKg
        )
        let draft = DraftExercise(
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
            isReducedDay: context.isReduced || maintenanceSets != nil || resolved.isVolumeReduced,
            isVolumeTrialIncrease: resolved.isVolumeTrialIncrease
        )
        var applied = Self.applying(context.cycleOption, to: draft)
        applied.isVolumeTrialReduction = resolved.isVolumeReduced && !context.isReduced
            && maintenanceSets == nil && (context.cycleOption == nil || context.cycleOption == .keep)
        return applied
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

    func warmUpPlan(
        for target: ExerciseTarget, exercise: Exercise, settings: ProgressionSettings, primed: Bool,
        fallbackWeightKg: Double? = nil
    ) -> [WarmUpSet] {
        guard let first = target.sets.first else { return [] }
        return WarmUpPrescription.sets(
            workingWeightKg: first.weightKg ?? fallbackWeightKg ?? 0, reps: first.reps, targetRPE: first.targetRPE,
            equipment: exercise.equipment, incrementKg: settings.incrementKg, primed: primed, weightUnit: weightUnit
        )
    }

    static func prefilledSets(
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

    static func draftSets(_ plan: [WarmUpSet]) -> [DraftSet] {
        plan.map { DraftSet(weightKg: $0.weightKg, reps: $0.reps, isWarmUp: true) }
    }

    /// Whether the muscles of `exercise` were worked (primary or secondary) by an exercise before `id` in the session.
    static func isPrimed(_ exercise: Exercise, after earlier: some Sequence<DraftExercise>) -> Bool {
        let worked = earlier.reduce(into: Set<MuscleGroup>()) { worked, previous in
            worked.formUnion(previous.exercise.primaryMuscles)
            worked.formUnion(previous.exercise.secondaryMuscles)
        }
        return !exercise.primaryMuscles.isDisjoint(with: worked)
    }
}
