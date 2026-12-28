import Analytics
import Domain
import Foundation
import PresentationKit

// Plain-language descriptions for the Plan screen. Every line names its evidence level.

extension BlockReason {
    var text: String {
        switch self {
        case .periodizationOptionalForStrength:
            L10n.text("Variation may help 1RM strength, but a fixed block calendar is not required for progress.")
        case .continueIfEffective:
            L10n.text("Continue if progressing and recovering well. Elapsed weeks alone do not require a change.")
        case .declaredPlan:
            L10n.text("Your declared block sets the timing. Changing focus remains your choice.")
        case .periodizationOptionalForHypertrophy:
            L10n.text("For muscle growth the periodisation model matters little; volume and effort matter more.")
        case let .blockLengthReached(weeks):
            L10n.format("This block has run for {1} weeks. The suggested review point is a coaching heuristic.", weeks)
        case let .stallsInBlock(lifts):
            L10n.format(
                "{1} stalled lifts: review progression. Stalls alone do not require a new focus or establish fatigue.",
                lifts
            )
        case let .peakForTargetDate(weeksLeft):
            L10n.format(
                "{1} weeks to your target: consider specific strength practice and a taper. Timing is heuristic.",
                weeksLeft
            )
        case .balanceStrengthAndSize:
            L10n.text("Alternating size and strength blocks is optional; timing is a coaching heuristic.")
        }
    }
}

extension BalanceFinding {
    func text(names: [UUID: String]) -> String {
        switch self {
        case let .focusStreak(focus, sessions):
            return L10n.format(
                "{1} {2} sessions in a row. Heuristic: review your goal, continue if effective, or declare a block.",
                sessions, focus.displayName.lowercased()
            )
        case let .exerciseFocusMismatch(exerciseID, declared, observed):
            return L10n.format(
                "{1} is set to {2} but trained as {3}. Adjust its reps and load, or its focus.",
                names[exerciseID] ?? L10n.text("An exercise"),
                declared.displayName.lowercased(), observed.displayName.lowercased()
            )
        case let .sessionFocusMismatch(_, declared, observed):
            return L10n.format(
                "A {1} session was trained as {2}.", declared.displayName.lowercased(), observed.displayName.lowercased()
            )
        case let .noHeavyWorkOnPriorityLift(exerciseID, days):
            return L10n.format(
                "{1}: no heavy sets (≤ 6 reps near your max) in {2} days. 1RM strength needs heavy loads.",
                names[exerciseID] ?? L10n.text("A priority lift"), days
            )
        case let .muscleSingleFocus(muscle, focus):
            return L10n.format(
                "{1} is only trained for {2}. Review your goal; variety is optional while progressing.",
                muscle.displayName, focus.displayName.lowercased()
            )
        case let .lowVolume(muscle, weeklySets, days, reviewPoint):
            let count = L10n.format(
                "{1}: {2} logged fractional sets/week over {3} days.",
                muscle.displayName, weeklySets.formatted(.number.precision(.fractionLength(1))), days
            )
            let method = L10n.text("Direct sets count as 1, indirect as 0.5. Muscle mappings may be incomplete.")
            let reason = L10n.format(
                "Below {1} is a heuristic review point. Dose response varies and benefits can diminish.",
                reviewPoint.formatted(.number.precision(.fractionLength(1)))
            )
            return [count, method, reason].joined(separator: " ")
        }
    }
}
