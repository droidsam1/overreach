import Domain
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
        guard let loadedDay, nextAction == .reviewRun,
              let session = completedSessions.first(where: {
                  $0.id.isRun && CalendarDay($0.startedAt, calendar: calendar) == loadedDay
              }), let activityID = session.id.activityID, let source = session.id.source else {
            return false
        }
        return runLinkSuggestions.contains { suggestion in
            CalendarDay(suggestion.candidate.activity.startedAt, calendar: calendar) == loadedDay
                && suggestion.candidate.activity.id == activityID
                && suggestion.candidate.activity.source == source
                && suggestion.candidate.entry.day == loadedDay
                && suggestion.candidate.entry.completion == nil && !suggestion.candidate.entry.isPostponed
                && suggestion.candidate.entry.purpose != .rest
        }
    }
}

private extension TodayDone.SessionID {
    var isRun: Bool {
        if case .run = self { return true }
        return false
    }

    var activityID: String? {
        guard case let .run(_, id) = self else { return nil }
        return id
    }

    var source: DataSourceKind? {
        guard case let .run(source, _) = self else { return nil }
        return source
    }
}
