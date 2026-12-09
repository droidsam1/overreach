import DesignSystem
import Domain

extension WeekDayKind {
    /// The one place a `WeekDayState` becomes a circle (ADR-0014: `DesignSystem` knows no domain types, features may
    /// not depend on each other, so the mapping lives here). Today and Plan both draw their week strip with it, so a
    /// planned run is a run on both. Today's circle is a ring until the day is done.
    public init(_ state: WeekDayState, isToday: Bool) {
        if isToday, state.isOpen {
            self = .today
            return
        }
        self = switch state {
        case .strengthDone, .bothDone: .strengthDone
        case .runDone: .runDone
        case .restLogged: .restLogged
        case .plannedStrength: .plannedStrength
        case .plannedRun: .plannedRun
        case .empty: .empty
        }
    }
}
