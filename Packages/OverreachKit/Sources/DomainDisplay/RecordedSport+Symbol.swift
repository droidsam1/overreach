import DesignSystem
import Domain

extension RecordedSport {
    public var symbolName: String {
        switch self {
        case .strength: Symbols.strength
        case .running: Symbols.run
        case .cycling: Symbols.cycling
        case .swimming: Symbols.swimming
        }
    }
}
