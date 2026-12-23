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

    public var doneToday: TodayDone? {
        doneToday(continuing: nil)
    }

    public func doneToday(continuing workout: WorkoutContinuation?) -> TodayDone? {
        switch nextAction(continuing: workout) {
        case .restLogged:
            TodayDone(title: L10n.text("Rest logged"), sessions: [],
                      tomorrow: completedSessions.isEmpty ? tomorrowSessions : [])
        case .trainedToday, .reviewRun:
            completedTrainingToday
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

    var runReviewTitle: String? {
        guard nextAction == .reviewRun else { return nil }
        return hasSameDayRunLinkCandidate
            ? L10n.text("Review the run before updating your plan.")
            : L10n.text("Review today's planned run.")
    }

    var runReviewExplanation: String? {
        guard nextAction == .reviewRun else { return nil }
        return hasSameDayRunLinkCandidate
            ? L10n.text("This run is recorded. Choose a matching plan entry below, or leave the entries unchanged.")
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
