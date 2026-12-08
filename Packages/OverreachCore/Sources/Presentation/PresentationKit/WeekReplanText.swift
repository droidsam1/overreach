import Analytics

public enum WeekReplanText {
    /// Lead with the reason for an actual edit. A trigger can be present without changing a session.
    public static func leadingReason(_ proposal: WeekReplanner.Proposal) -> String {
        let reason = proposal.changes.lazy.compactMap { proposal.reasons[$0] }.first {
            $0 != .makesRoomForKeySession
        }
        guard let reason else {
            return L10n.text("Missed sessions changed this week's plan.")
        }
        return text(for: reason)
    }

    public static func text(for reason: WeekReplanner.Reason) -> String {
        switch reason {
        case .missedKeySession:
            L10n.text("A key session was missed.")
        case let .lowReadiness(days):
            L10n.format("Readiness has been low for {1} days.", days)
        case .backFromIllness:
            L10n.text("Ease back into training after illness.")
        case .makesRoomForKeySession:
            L10n.text("This frees a day for a key session.")
        case let .notMadeUp(_, _, because):
            text(for: because)
        }
    }

    private static func text(for reason: WeekReplanner.NotMadeUp) -> String {
        switch reason {
        case .supporting: L10n.text("Making up a supporting session would add fatigue.")
        case .noFreeDay: L10n.text("No available day leaves enough recovery time.")
        case .raceSoon: L10n.text("The race is too close to make up this session.")
        case .illness: L10n.text("Return gradually after illness.")
        case .lifeStress: L10n.text("You reported unusual stress.")
        }
    }
}
