import Domain
import Foundation
import PresentationKit

extension TodayModel {
    public var maintenanceContext: String? {
        guard let day = loadedDay, let intent = questionProfile?.strengthMaintenance,
              intent.contains(day) else { return nil }
        let priority: String = switch intent.priority {
        case .running: L10n.text("Running priority")
        case .busySchedule: L10n.text("Busy schedule")
        case .strengthRetention: L10n.text("Strength retention")
        }
        let dates = L10n.format("Strength maintenance · {1} · {2}–{3}", priority,
                                intent.start.startDate(in: calendar).formatted(date: .abbreviated, time: .omitted),
                                intent.end.startDate(in: calendar).formatted(date: .abbreviated, time: .omitted))
        let review = day >= intent.review ? L10n.text("Review your maintenance dose in Plan.") : ""
        return [dates, L10n.text("The reduced set dose does not override today's readiness or symptom limits."), review]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
}
