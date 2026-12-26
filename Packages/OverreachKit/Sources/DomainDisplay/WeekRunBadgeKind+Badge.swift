import DesignSystem
import Domain

extension WeekRunBadgeKind {
    public init(_ badge: WeekRunBadge) {
        self = switch badge {
        case .done: .done
        case .pending: .pending
        case .optional: .optional
        case .missed: .missed
        }
    }
}
