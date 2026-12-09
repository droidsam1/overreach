/// What one day of a training week is. The single vocabulary of every surface that draws a week (Today, Plan): a
/// planned run is never a strength session, and a screen cannot invent a state of its own.
///
/// `TrainingServices` decides the state (`WeekProgress.Day.state`), `PresentationKit` words it and `DesignSystem`
/// draws it: filled = done, outline = planned, symbol and colour = the activity (`docs/design/today-visual.md`).
public enum WeekDayState: Hashable, Sendable, CaseIterable {
    case strengthDone, runDone, bothDone, restLogged
    /// Something is planned and not done. A strength session wins when a run is planned too.
    case plannedStrength, plannedRun
    /// Nothing done, nothing planned.
    case empty

    /// Whether the day can still change today: planned or empty, not done and not rest. Today's circle is a ring
    /// while the day is open.
    public var isOpen: Bool {
        switch self {
        case .plannedStrength, .plannedRun, .empty: true
        case .strengthDone, .runDone, .bothDone, .restLogged: false
        }
    }
}
