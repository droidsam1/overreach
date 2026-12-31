import Domain

extension LoggedFlow {
    public var displayName: String {
        switch self {
        case .noFlow: L10n.text("No bleeding")
        case .spotting: L10n.text("Spotting")
        case .unspecified: L10n.text("Bleeding, amount not set")
        case .light: L10n.text("Light flow")
        case .medium: L10n.text("Medium flow")
        case .heavy: L10n.text("Heavy flow")
        }
    }
}

extension BleedingSign {
    public var displayName: String {
        switch self {
        case .soakingHourly: L10n.text("Soaking a pad or tampon every hour for several hours")
        case .faintOrDizzy: L10n.text("Fainting or dizziness")
        case .largeClots: L10n.text("Large clots")
        case .doubleProtection: L10n.text("Needing double protection")
        case .changingEvery2h: L10n.text("Changing protection every 2 hours or more often")
        case .flooding: L10n.text("Sudden flooding")
        case .stopsActivities: L10n.text("Pain that stops daily activities")
        }
    }
}

extension LHTestResult {
    public var displayName: String {
        switch self {
        case .positive: L10n.text("Positive test")
        case .negative: L10n.text("Negative test")
        }
    }
}

public enum CycleSymptomText {
    /// The four steps of a symptom, from 0.
    public static var severities: [String] {
        [L10n.text("None"), L10n.text("Mild"), L10n.text("Moderate"), L10n.text("Severe")]
    }

    public static var cramps: String { L10n.text("Cramps") }
    public static var fatigue: String { L10n.text("Fatigue") }
    public static var headache: String { L10n.text("Headache") }
    public static var bloating: String { L10n.text("Bloating") }
}
