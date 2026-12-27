import Analytics

extension ProgressionReason {
    /// Shared by the logger and the next-exposure summary.
    public var holdExplanation: String? {
        switch self {
        case .repeatAfterHighEffort, .holdLoadAfterHighEffort:
            L10n.text("Effort was high. Repeat the load or use less weight to keep more reps in reserve.")
        case .repeatBeforeLargeRepRangeJump:
            L10n.text(
                "The next load is a large jump even at the low end of the range. Repeat or adjust your rep range."
            )
        default:
            nil
        }
    }
}
