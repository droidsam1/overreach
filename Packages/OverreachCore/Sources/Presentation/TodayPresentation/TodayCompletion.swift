import Domain
import PresentationKit

extension TodayModel {
    public func primaryActionTitle(continuing workout: WorkoutContinuation? = nil) -> String? {
        if fuellingGuidance?.needsClinician == true { return nil }
        if workout == nil, nextAction == .deload, case let .proposed(explanation) = deloadAdvice?.state {
            return DeloadProposalText.start(steadier: explanation.lifeStress == .reported)
        }
        return nextAction(continuing: workout).title
    }

    /// Only replace the competing run review. Recovery and safety messages retain their usual priority.
    public func heroCopy(continuing workout: WorkoutContinuation?) -> (title: String, reason: String) {
        guard nextAction == .reviewRun, readinessLevel != .amber,
              case let .continueWorkout(action) = nextAction(continuing: workout),
              let title = NextAction.continueWorkout(action).title else { return (heroTitle, heroReason) }
        guard fuellingGuidance == nil, painGuidance == nil, checkIn?.legResponse != .limited else {
            return (title, heroReason)
        }
        switch action {
        case .resume: return (title, L10n.text("Your current workout is still in progress."))
        case .reviewDraft: return (title, L10n.text("Review the saved workout before starting another session."))
        }
    }

    public var doneToday: TodayDone? {
        doneToday(continuing: nil)
    }

    public func doneToday(continuing workout: WorkoutContinuation?) -> TodayDone? {
        switch nextAction(continuing: workout) {
        case .restLogged:
            TodayDone(title: L10n.text("Rest logged"), sessions: [],
                      tomorrow: completedSessions.isEmpty ? tomorrowSessions : [])
        case .reviewRun where readinessLevel == .amber: nil
        case .trainedToday, .reviewRun: completedTrainingToday
        default:
            nil
        }
    }

    /// Recorded work that remains visible when safety or another higher-priority action leads the hero.
    public var completedTrainingToday: TodayDone? {
        completedSessions.first.map {
            TodayDone(title: $0.title, sessions: completedSessions, tomorrow: tomorrowSessions)
        }
    }

    public func additionalReviewReason(continuing workout: WorkoutContinuation?) -> String? {
        guard workout == nil, let runReviewExplanation, heroReason != runReviewExplanation else { return nil }
        return runReviewExplanation
    }

    var runReviewTitle: String? {
        guard nextAction == .reviewRun, readinessLevel != .amber else { return nil }
        return hasSameDayRunLinkCandidate
            ? L10n.text("Review the run before updating your plan.")
            : L10n.text("Review today's planned run.")
    }

    var runReviewExplanation: String? {
        guard nextAction == .reviewRun else { return nil }
        return hasSameDayRunLinkCandidate
            ? L10n.text("A run was recorded. Choose a matching plan entry below, or leave the entries unchanged.")
            : L10n.text("A run remains on today's plan. Open Run details to review it.")
    }

    private var hasSameDayRunLinkCandidate: Bool {
        guard let loadedDay else { return false }
        return runLinkSuggestions.contains { suggestion in
            let candidate = suggestion.candidate
            let activity = candidate.activity
            return candidate.entry.day == loadedDay && candidate.entry.completion == nil
                && !candidate.entry.isPostponed && candidate.entry.purpose != .rest
                && completedSessions.contains { $0.id == .run(activity.source, activity.id) }
        }
    }
}
