/// The run of a day that also has a lift. The circle shows the lift; this is the small badge on it.
public enum WeekRunBadge: Hashable, Sendable, CaseIterable {
    case done, pending, optional, missed
}

/// What one day of a training week is. The single vocabulary of every surface that draws a week (Today, Plan): a
/// planned run is never a strength session, and a screen cannot invent a state of its own.
///
/// `TrainingServices` decides the state (`WeekProgress.Day.state`), `PresentationKit` words it and `DesignSystem`
/// draws it: filled = done, outline = planned, symbol and colour = the activity (`docs/design/today-visual.md`).
public enum WeekDayState: Hashable, Sendable, CaseIterable {
    case strengthDone, runDone, bothDone, cardioDone, restLogged, restImplied, missed
    /// Required work that is planned and not done. A strength session wins when a run is planned too.
    case plannedStrength, plannedRun, plannedOptionalStrength, plannedOptionalRun
    /// Nothing done, nothing planned.
    case empty

    /// Whether the day can still change today. Today is shown as a halo around this day's state.
    public var isOpen: Bool {
        switch self {
        case .plannedStrength, .plannedRun, .plannedOptionalStrength, .plannedOptionalRun, .empty: true
        case .strengthDone, .runDone, .bothDone, .cardioDone, .restLogged, .restImplied, .missed: false
        }
    }
}
