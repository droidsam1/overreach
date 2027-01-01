import Foundation
import Domain
import Analytics
import PresentationKit

/// An optional explanation of a finished block week. It never changes the prescription.
public struct InterruptedWeekExplanation: Hashable, Sendable {
    public enum Context: Hashable, Sendable {
        case plannedReduction, maintenance, illness, warningSigns, missedRequired
    }

    public let week: Int
    public let context: Context
    public let summary: String
    public let nextAction: String

    public static func make(
        block: TrainingBlock, weeks: [PlanWeek], historyAvailable: Bool, checkIns: [CheckIn]?,
        maintenance: StrengthMaintenanceIntent? = nil
    ) -> Self? {
        guard historyAvailable, let finished = weeks.last(where: { !$0.isCurrent }),
              finished.planned > 0, finished.done < finished.planned,
              let current = weeks.last, current.isCurrent, current.done < current.planned
        else { return nil }
        let adjustment = block.adjustment(week: finished.week)
        let reduced = (adjustment?.setsMultiplier.map { $0 < 1 } ?? false)
            || (adjustment?.rpeOffset.map { $0 < 0 } ?? false)
        let sick = checkIns?.contains { $0.isSick && $0.day >= finished.start && $0.day <= finished.end } ?? false
        let laterIllness = checkIns?.contains { $0.isSick && $0.day > finished.end } ?? false
        let warning = checkIns?.contains {
            $0.exerciseWarningSigns == true && $0.day >= finished.start
        } ?? false
        guard !laterIllness || warning else { return nil }
        let maintaining = maintenance.map {
            $0.isValid && $0.start <= finished.end && $0.end >= finished.start
        } ?? false
        let context: Context
        let action: String
        if warning {
            context = .warningSigns
            action = HealthAdviceText.exerciseWarningAdvice
        } else if sick {
            context = .illness
            action = L10n.text("Rest while ill. When symptoms ease, return gradually with a shorter session.")
        } else if maintaining {
            context = .maintenance
            action = L10n.text("Keep your maintenance plan and review it on your chosen date.")
        } else if reduced {
            context = .plannedReduction
            action = L10n.text("Keep the planned lighter week and return to the usual schedule when ready.")
        } else {
            // An unreadable check-in history cannot establish why a session was missed.
            guard checkIns != nil else { return nil }
            context = .missedRequired
            action = L10n.text("Resume the normal schedule when ready, or choose a shorter session. Do not double up.")
        }
        return Self(
            week: finished.week, context: context,
            summary: L10n.format("Block week {1}: {2} of {3} required sessions completed.", finished.week,
                                 min(finished.done, finished.planned), finished.planned),
            nextAction: action
        )
    }

    public var urgency: String? {
        context == .warningSigns ? HealthAdviceText.exerciseWarningUrgency : nil
    }

    public var evidence: String {
        let reference: EvidenceReference
        switch context {
        case .warningSigns: reference = ReadinessEvidence.reportedSymptoms
        case .illness: reference = PlanEvidence.illness
        default: reference = PlanEvidence.heuristics
        }
        return reference.level.displayName
    }

    public var explanation: String {
        switch context {
        case .plannedReduction: L10n.text("This week included a planned reduction in training.")
        case .maintenance: L10n.text("A maintenance period overlapped this week.")
        case .warningSigns: L10n.text("Symptoms to discuss with a clinician")
        case .illness: L10n.text("Illness was reported during this week.")
        case .missedRequired:
            L10n.text("Some required sessions were not completed. One week does not establish a plateau.")
        }
    }
}
