import Domain

extension RecordedSport {
    public var displayName: String {
        switch self {
        case .strength: L10n.text("Strength")
        case .running: L10n.text("Running")
        case .cycling: L10n.text("Cycling")
        case .swimming: L10n.text("Swimming")
        }
    }

    public var accessibilityName: String { displayName }
}
