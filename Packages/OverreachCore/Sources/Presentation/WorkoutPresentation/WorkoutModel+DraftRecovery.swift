import Analytics
import Domain
import Foundation
import PresentationKit

extension WorkoutModel {
    /// Finishes, or asks first when some exercises are unfinished (`isConfirmingUnfinished`).
    public func requestFinish() async {
        guard !isSavingSession, !isPreparingSession else { return }
        if unfinishedExerciseNames.isEmpty {
            await finish()
        } else {
            isConfirmingUnfinished = true
        }
    }

    nonisolated static func isUnfinished(_ exercise: DraftExercise) -> Bool {
        let working = exercise.workingSets
        return working.contains(where: \.isDone)
            && working.contains { !$0.isDone && $0.isSkipped != true }
    }

    func makeSummary(
        of session: StrengthSession, targets: [UUID: ExerciseTarget], now: Date
    ) async -> SessionReport {
        let history = (try? await workouts.completeSessions(
            from: now.addingTimeInterval(-Self.historyWindow), to: now
        )) ?? []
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

    func close(cancelPendingRestAlert: Bool = false) {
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
        usesLightLoad = pendingDraft.usesLightLoad ?? false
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
            rotationRPECap: rotationRPECap, usesLightLoad: usesLightLoad ? true : nil,
            startsFromRotationHistory: startsFromRotationHistory ? true : nil,
            rotationCap: rotationCap, autoAdjustPendingSets: autoAdjustPendingSets, dose: workoutDose,
            setsBeforeShortening: setsBeforeShortening, pairs: pairs, pairNotice: pairNotice,
            recommendationLog: recommendationLog
        )
    }

    func readSavedDraft() {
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

    func clearStoredDraft() -> Bool {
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
}
