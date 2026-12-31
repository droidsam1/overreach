import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

extension WorkoutModel {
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
                withdrawRewrittenSuggestions(for: exercises[position])
                exercises[position] = refreshed
            }
        }
    }

    public func targetSummary(for exercise: DraftExercise) -> TargetSummary {
        let summary = exercise.summary(format: format)
        return cycleOption == .byEffort ? summary.byEffort() : summary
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
}
