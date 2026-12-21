import DesignSystem
import Domain

extension RecordedSport {
    /// Symbol used by compact recorded day markers. Keep sport-to-SF-Symbol mapping at the display boundary.
    public var symbolName: String {
        switch self {
        case .strength: Symbols.strength
        case .running: Symbols.run
        case .cycling: Symbols.cycling
        case .swimming: Symbols.swimming
        }
    }
}
