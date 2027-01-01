import Domain

extension TrainingBlock.RoutineVariantReason {
    public var displayName: String {
        switch self {
        case .volumeExperiment: L10n.text("Temporary set change")
        case .deload: L10n.text("Deload")
        case .returnAfterDeload: L10n.text("Return after deload")
        case .returnAfterBreak: L10n.text("Return after break")
        }
    }
}
