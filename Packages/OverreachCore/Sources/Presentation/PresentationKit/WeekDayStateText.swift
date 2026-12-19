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
    public func accessibilityLabel(weekday: String, isToday: Bool, overridingText: String? = nil) -> String {
        let description = overridingText ?? text
        return isToday
            ? L10n.format("{1}, today: {2}", weekday, description)
            : L10n.format("{1}: {2}", weekday, description)
    }
}
