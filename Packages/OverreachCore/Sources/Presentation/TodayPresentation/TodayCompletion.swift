import PresentationKit

extension TodayModel {
    public var doneToday: TodayDone? {
        switch nextAction {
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
}
