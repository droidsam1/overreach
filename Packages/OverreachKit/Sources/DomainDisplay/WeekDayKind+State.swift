import DesignSystem
import Domain

extension WeekDayKind {
    /// The one place a `WeekDayState` becomes a circle (ADR-0014: `DesignSystem` knows no domain types, features may
    /// not depend on each other, so the mapping lives here). Today and Plan both draw their week strip with it, so a
    /// planned run is a run on both. Today is a separate halo property on `WeekDay`.
    public init(_ state: WeekDayState, isToday: Bool) {
        self = switch state {
        case .strengthDone, .bothDone: .strengthDone
        case .runDone: .runDone
        case .cardioDone: .cardioDone
        case .restLogged: .restLogged
        case .restImplied: .restImplied
        case .missed: .missed
        case .plannedStrength: .plannedStrength
        case .plannedRun: .plannedRun
        case .plannedOptionalStrength: .plannedOptionalStrength
        case .plannedOptionalRun: .plannedOptionalRun
        case .empty: .empty
        }
        _ = isToday
    }
}
