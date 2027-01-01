import Analytics
import Domain
import Foundation

extension RoutineSessionDose {
    public var reason: String? {
        switch self {
        case let .variant(variant):
            switch variant.reason {
            case .volumeExperiment: L10n.text("Your plan includes a temporary set change for this workout.")
            case .deload: L10n.text("Your plan calls for a lighter workout this week.")
            case .returnAfterDeload: L10n.text("Your plan adjusts your first workouts after a deload.")
            case .returnAfterBreak: L10n.text("Your plan adjusts your first workouts after a break.")
            }
        case let .returnAfterBreak(daysOff):
            L10n.format("{1} days since your last session. This workout aims for one more rep in reserve.", daysOff)
        default:
            nil
        }
    }
}
