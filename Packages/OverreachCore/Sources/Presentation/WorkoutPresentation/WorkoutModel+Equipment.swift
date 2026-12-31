import Analytics
import Domain
import Foundation
import PresentationKit

extension WorkoutModel {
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
        let context = Preparation(routine: nil, focus: focus, dose: sessionDose, cap: rotationRPECap, primed: true,
                                  scaleLightLoad: usesLightLoad, cycleOption: cycleOption)
        var replacement = await prepare(substitute, id: UUID(), context: context, sessions: sessions, now: now)
        let comparable = substitute.equipment != .bodyweight
            && ExerciseExposure.history(of: substitute.id, in: sessions).count >= 2
        let maximumRPE = substitutionRPECap
        replacement.prepareSubstitution(
            original: original, count: count, comparable: comparable,
            carriesIntent: focus == .hypertrophy && permitsSubstitutionDose(original), maximumRPE: maximumRPE
        )
        replacement.focus = focus
        replacement.isFocusInferred = false
        replacement.restSeconds = FocusPrescription.for(focus ?? .hypertrophy).restSeconds
        let choice = substitutionChoices(for: original, query: "", focus: focus, feasible: feasible)
            .first { $0.id == substitute.id }
        let assisted = substitute.effectiveProgressionProfile == .assistedBodyweight
        let loads = replacement.target.sets.compactMap(\.weightKg)
        let limit = comparable && (rotationRPECap != nil || sessionDose.deload != nil)
            ? (assisted ? loads.max() : loads.min()) : nil
        return SubstitutionPreview(
            original: original, replacement: replacement,
            basis: comparable
                ? L10n.text("Based on this exercise's own history. Confirm the equipment and starting load.")
                : L10n.text(
                    "First-set calibration: choose a conservative load or difficulty, then adjust reps and effort."
                ),
            explanation: choice?.explanation ?? L10n.text("Goal preservation is unconfirmed."),
            maximumRPE: maximumRPE, loadLimitKg: limit, isAssisted: assisted
        )
    }

    @discardableResult
    public func applySubstitution(_ preview: SubstitutionPreview, load: String, difficulty: String) -> Bool {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == preview.original.id }),
              exercises[index] == preview.original else { return false }
        var replacement = preview.replacement
        let bodyweight = replacement.exercise.equipment == .bodyweight
        let weight = bodyweight ? nil : SubstitutionPreview.parsedLoad(load, unit: weightUnit)
        guard preview.canApply(load: load, difficulty: difficulty, unit: weightUnit), bodyweight || weight != nil else {
            return false
        }
        if let weight, !preview.permitsLoad(kg: weight) { return false }
        pairs.removeAll { $0.contains(preview.original.exercise.id) }
        rest.stop()
        for position in replacement.sets.indices { replacement.sets[position].weightKg = weight }
        for position in replacement.target.sets.indices { replacement.target.sets[position].weightKg = weight }
        if cycleOption == .byEffort {
            let entered = replacement.sets
            replacement = Self.applying(.byEffort, to: replacement)
            // The load the athlete typed stays in their sets; only the target goes without one.
            replacement.sets = entered.filter { !$0.isWarmUp }
        }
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
}
