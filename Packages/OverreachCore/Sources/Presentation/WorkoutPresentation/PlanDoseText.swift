import Analytics
import Domain
import PresentationKit

enum PlanDoseText {
    static func preview(_ dose: PlanDosePreview, format: Format) -> [String] {
        var result: [String]
        if let before = dose.before, let after = dose.after {
            result = knownDose(before: before, after: after, reduces: dose.reducesDose == true,
                               week: dose.selectedWeek, format: format)
        } else {
            result = unknownDose(dose.unknowns)
        }
        if let base = dose.baseWeeklySets {
            result.append(L10n.format(
                "Base rotation at original cadence: {1} working sets/week.", format.number(base)
            ))
        }
        if dose.hasOptionalSessions {
            result.append(L10n.text(
                "These averages use the target cadence. Optional routines and session limits stay unchanged."
            ))
        }
        if dose.hasHighSessionVolume {
            result.append(L10n.text(
                "The existing per-session muscle-volume check is still high (coaching heuristic). "
                    + "No extra sets are added."
            ))
        }
        result.append(L10n.text(
            "With weekly volume equated, frequency has little independent effect on muscle growth; "
                + "strength may benefit from more frequent practice (strong evidence). "
                + "This does not predict equal outcomes after losing sets."
        ))
        result.append(HealthAdviceText.disclaimer)
        return result
    }

    private static func knownDose(
        before: MuscleBalance.Input, after: MuscleBalance.Input, reduces: Bool, week: Int?, format: Format
    ) -> [String] {
        var result: [String]
        if let week {
            result = [L10n.format(
                "Week {1} at target cadence: {2} → {3} working sets.",
                String(week), format.number(before.weekly.workingSets), format.number(after.weekly.workingSets)
            )]
        } else {
            result = [L10n.format(
                "Target rotation average: {1} → {2} working sets/week.",
                format.number(before.weekly.workingSets), format.number(after.weekly.workingSets)
            )]
        }
        if reduces {
            result.append(L10n.format(
                "This removes {1} working sets/week on average. Equal gains are not guaranteed.",
                format.number(before.weekly.workingSets - after.weekly.workingSets)
            ))
        } else {
            result.append(L10n.text(
                "The total set count is unchanged in this projection; individual muscles may still lose work."
            ))
        }
        if week != nil {
            result.append(L10n.text(
                "This week uses planned adjustments and active maintenance caps. "
                    + "Rotation assumes every target session was completed in order."
            ))
        } else {
            result.append(L10n.text(
            "Averages follow the base rotation over the block, or a full rotation without an end date. "
                + "Defaults fill unspecified sets. Unilateral sets count once per side, not twice."
            ))
        }
        if before.weekly.hasUnmappedSets || after.weekly.hasUnmappedSets {
            result.append(L10n.text("Some muscle mappings are missing; muscle totals below are partial."))
        }
        for muscle in MuscleGroup.allCases {
            let old = before.weekly.fractionalSets[muscle, default: 0]
            let new = after.weekly.fractionalSets[muscle, default: 0]
            guard old > 0 || new > 0 else { continue }
            result.append(L10n.format(
                "{1}: {2} → {3} sets/week (direct + half indirect).",
                muscle.displayName, format.number(old), format.number(new)
            ))
        }
        return result
    }

    private static func unknownDose(_ unknowns: Set<PlanDosePreview.Unknown>) -> [String] {
        var result = [L10n.text("Weekly dose is unknown; equal-volume outcomes cannot be inferred.")]
        if unknowns.contains(.routines) {
            result.append(L10n.text("A rotation routine is missing, empty or not a strength routine."))
        }
        if unknowns.contains(.exercises) {
            result.append(L10n.text("Some exercises are missing from the catalog."))
        }
        if unknowns.contains(.settings) {
            result.append(L10n.text("Progression settings are unavailable for unspecified prescriptions."))
        }
        if unknowns.contains(.weekOverrides) {
            result.append(L10n.text(
                "Temporary weekly prescriptions or timed holds prevent a base-dose comparison."
            ))
        }
        return result
    }
}
