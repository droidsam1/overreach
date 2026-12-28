import Analytics
import Foundation

extension StallSuggestion {
    /// The suggestion in plain words, with its reason.
    public var text: String { text(format: Format()) }

    public func text(format: Format) -> String {
        switch self {
        case .checkSmallerIncrement:
            L10n.text("Are smaller load increments available? Check your equipment before reducing the jump.")
        case .switchToDoubleProgression:
            L10n.text(
                "Switch to a rep range (double progression): adding reps before load gives you more small steps to "
                    + "progress."
            )
        case .changeRepRange:
            L10n.text("Change the rep range for a few weeks: a different stimulus often gets progress going again.")
        case let .addSet(weekly, range):
            L10n.format(
                "Consider adding a set: {1} fractional sets for this muscle in the last complete week "
                    + "(logged direct and indirect work), below the coaching range "
                    + "of {2}–{3}.",
                format.number(weekly, maxFractionDigits: 1),
                format.number(range.lowerBound, maxFractionDigits: 1),
                format.number(range.upperBound, maxFractionDigits: 1)
            )
        case let .removeSet(weekly, range):
            L10n.format(
                "Consider removing a set: {1} fractional sets for this muscle in the last complete week "
                    + "(logged direct and indirect work), above the coaching range "
                    + "of {2}–{3}. "
                    + "Fatigue may contribute.",
                format.number(weekly, maxFractionDigits: 1),
                format.number(range.lowerBound, maxFractionDigits: 1),
                format.number(range.upperBound, maxFractionDigits: 1)
            )
        case let .swapVariation(weeks):
            L10n.format(
                "Swap to a close variation for {1}–{2} weeks, then come back: the new movement is easier to progress "
                    + "and keeps the muscles working.",
                weeks.lowerBound, weeks.upperBound
            )
        case let .deloadLift(reduction):
            L10n.format(
                "Deload this lift for a week (−{1}) to shed fatigue, then build back up.",
                (reduction * 100).formatted() + " %"
            )
        }
    }
}
