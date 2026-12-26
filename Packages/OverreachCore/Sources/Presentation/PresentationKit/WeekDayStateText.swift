import Domain
import Foundation

extension WeekDayState {
    /// "Strength done", "Planned"… The words of the state, the same on every screen that draws a week.
    public var text: String {
        switch self {
        case .strengthDone: L10n.text("Strength done")
        case .runDone: L10n.text("Run done")
        case .bothDone: L10n.text("Strength and run done")
        case .cardioDone: L10n.text("Cycling or swimming recorded")
        case .restLogged: L10n.text("Rest logged")
        case .restImplied: L10n.text("Rest, not logged")
        case .missed: L10n.text("Missed")
        case .plannedStrength, .plannedRun: L10n.text("Planned")
        case .plannedOptionalStrength: L10n.text("Optional strength")
        case .plannedOptionalRun: L10n.text("Optional run")
        case .empty: L10n.text("Nothing planned")
        }
    }

    /// "Wednesday, today: Planned" or "Tuesday: Run done".
    public func accessibilityLabel(
        weekday: String, isToday: Bool, overridingText: String? = nil, runBadge: WeekRunBadge? = nil
    ) -> String {
        let description = overridingText ?? description(runBadge: runBadge)
        return isToday
            ? L10n.format("{1}, today: {2}", weekday, description)
            : L10n.format("{1}: {2}", weekday, description)
    }

    /// Names both parts of a day with a lift and a run.
    private func description(runBadge: WeekRunBadge?) -> String {
        guard let runBadge, self != .bothDone else { return text }
        let lift = switch self {
        case .plannedStrength: L10n.text("Strength planned")
        case .missed: L10n.text("Strength missed")
        default: text
        }
        let run = switch runBadge {
        case .done: L10n.text("Run done")
        case .pending: L10n.text("Run planned")
        case .optional: L10n.text("Optional run")
        case .missed: L10n.text("Run missed")
        }
        return L10n.format("{1}, {2}", lift, run)
    }

    /// The sentence of a strip day, with the recorded sports the state itself does not name.
    public func accessibilityLabel(
        weekday: String, isToday: Bool, recorded sports: [RecordedSport], runBadge: WeekRunBadge?
    ) -> String {
        let recorded = L10n.format("Recorded: {1}", sports.map(\.displayName).formatted(.list(type: .and)))
        let label = accessibilityLabel(
            weekday: weekday, isToday: isToday, overridingText: self == .cardioDone ? recorded : nil,
            runBadge: runBadge
        )
        return self == .cardioDone || sports.isEmpty ? label : label + ". " + recorded
    }
}
