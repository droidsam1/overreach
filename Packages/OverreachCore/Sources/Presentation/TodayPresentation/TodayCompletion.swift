import PresentationKit

extension TodayModel {
    public var doneToday: TodayDone? {
        doneToday(continuing: nil)
    }

    public func doneToday(continuing workout: WorkoutContinuation?) -> TodayDone? {
        switch nextAction(continuing: workout) {
        case .restLogged:
            TodayDone(title: L10n.text("Rest logged"), sessions: [], tomorrow: tomorrowSessions)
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
        guard nextAction == .reviewRun, !runLinkSuggestions.isEmpty else { return nil }
        return L10n.text("Review the run before updating your plan.")
    }

    var runReviewExplanation: String? {
        guard nextAction == .reviewRun, !runLinkSuggestions.isEmpty else { return nil }
        return L10n.text("This run is recorded. Choose a matching plan entry below, or leave the entries unchanged.")
    }
}
