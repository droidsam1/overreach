import Domain
import Foundation

/// Local recording of next-set outcomes (ADR-0073). The log lives in the draft until the workout is saved.
extension WorkoutModel {
    /// The view reports a suggestion row when it first appears or changes.
    public func nextSetAdjustmentShown(_ adjustment: NextSetAdjustment, in id: DraftExercise.ID) {
        guard !isSavingSession, nextSetAdjustment(for: id) == adjustment else { return }
        record { $0.show(adjustment, entryID: id, at: clock()) }
    }

    /// Changes the log, if this workout is recorded and still may be.
    func record(_ change: (inout RecommendationLog) -> Void) {
        dropRecommendationLogIfNotAllowed()
        guard var log = recommendationLog else { return }
        change(&log)
        guard log != recommendationLog else { return }
        recommendationLog = log
        saveDraft()
    }

    /// Recording turned off, or off and on again, since the workout started.
    func dropRecommendationLogIfNotAllowed() {
        guard let startedAt, recommendationLog != nil,
              !recommendationProfile.keepsRecommendationLog(startedAt: startedAt) else { return }
        recommendationLog = nil
        saveDraft()
    }

    func reconcileRecommendations() {
        guard !isPreparingSession, !isRecoveringDraft, !isSavingSession else { return }
        record { log in
            log.reconcile(exercises) { nextSetAdjustment(for: $0.id) }
        }
    }

    func withdrawRewrittenSuggestions(for exercise: DraftExercise) {
        record { $0.withdrawRewritten(Set(exercise.sets.filter { !$0.isDone }.map(\.id))) }
    }

    /// The log to save with the finished workout; `nil` when it must not be kept. Reads the preference again.
    func recommendationLogToSave(_ resolved: RecommendationLog?, startedAt: Date) async -> RecommendationLog? {
        if let profile = try? await profiles?.profile() { recommendationProfile = profile }
        return recommendationProfile.keepsRecommendationLog(startedAt: startedAt) ? resolved : nil
    }
}
