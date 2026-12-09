import AIExchange
import Analytics
import Domain
import Foundation
import PresentationKit

// MARK: - Texts of issues and warnings

extension PlanImportModel {
    func text(_ warning: PlanWarning) -> String {
        switch warning {
        case let .ignoredField(path): L10n.format("Ignored: {1}. The app does not use this field.", path)
        case let .unreducedDeload(block):
            L10n.format(
                "Deload “{1}” has no reduction in weekly working sets or RPE compared with the previous block.", block
            )
        case let .sessionDuration(routine, minutes, limit):
            L10n.format(
                "“{1}” takes about {2} min including rests. Your limit is {3} min.", routine, minutes, limit
            )
        case let .weeklyVolume(block, muscle, sets, guide):
            L10n.format("“{1}” reaches {2} weekly fractional sets for {3}. The guide is {4}.",
                        block, format.number(sets), muscle.displayName, format.number(guide))
        case let .runOverSessionCeiling(day, warning):
            date(day) + ": " + ceilingText(warning)
        case let .hardRunAfterLegStrength(day):
            date(day) + ": " + L10n.text(
                "Hard run the day after leg strength. Tired legs can lower its quality; consider moving one of them."
            )
        case let .runSessionNotPlaced(block, session, week):
            L10n.format(
                "“{1}”, week {2}: run “{3}” has no free day that week, so it is left out.", block, week, session
            )
        case let .runStructureOverDuration(day, structure, duration):
            date(day) + ": " + L10n.format(
                "Warm-up, repetitions and cool-down add up to {1} min, more than the run’s {2} min.",
                structure, duration
            )
        case let .runStructureOverDistance(day, structure, distance):
            date(day) + ": " + L10n.format(
                "The repetitions add up to {1} m, more than the run’s {2} m.", structure, distance
            )
        }
    }

    func text(_ issue: PlanIssue) -> String {
        switch issue {
        case let .unreadable(failure):
            text(failure)
        case .empty:
            L10n.text("The plan has nothing to import.")
        case let .unknownExercise(name, closest?):
            L10n.format("Unknown exercise “{1}”. Closest: {2}.", name, closest)
        case let .unknownExercise(name, nil):
            L10n.format("Unknown exercise “{1}”.", name)
        case .missingExercise:
            L10n.text("Some exercise settings do not say which exercise.")
        case let .invalidValue(field, value, _):
            L10n.format("Invalid value in {1}: {2}.", field, value)
        case .unnamedRoutine, .emptyRoutine, .duplicateRoutine, .unknownRoutine, .prescriptionOutsideRoutine,
             .rewritesPastBlock, .overlappingBlocks:
            routineText(issue)
        case .needsHybridGoal, .completedRun, .unknownRun, .duplicateRun:
            runText(issue)
        }
    }

    private func text(_ failure: PlanMessageReader.Failure) -> String {
        switch failure {
        case .noJSON:
            L10n.text("No plan found. Copy the reply format into the chat and ask again.")
        case .notAPlan:
            L10n.text("This is not an Overreach plan.")
        case .newerVersion:
            L10n.text("This plan needs a newer version of the app.")
        case .unsupportedVersion:
            L10n.text("This plan uses a version the app does not know.")
        case let .invalid(detail):
            L10n.format("The plan could not be read: {1}.", detail)
        }
    }

    private func runText(_ issue: PlanIssue) -> String {
        switch issue {
        case .completedRun:
            L10n.text("The plan changes a run that is already done.")
        case let .unknownRun(id):
            L10n.format("The plan removes the run “{1}”, which is not planned.", id)
        case let .duplicateRun(id):
            L10n.format("Two runs share “{1}”.", id)
        default:
            L10n.text("Runs, a running goal and a discipline priority need a hybrid goal.")
        }
    }

    private func routineText(_ issue: PlanIssue) -> String {
        switch issue {
        case .unnamedRoutine:
            L10n.text("A routine has no name.")
        case let .emptyRoutine(name):
            L10n.format("Routine “{1}” has no exercises.", name)
        case let .duplicateRoutine(id):
            L10n.format("Two routines share the id “{1}”.", id)
        case let .unknownRoutine(name):
            L10n.format("A block uses the routine “{1}”, which is not in the plan or in your routines.", name)
        case let .prescriptionOutsideRoutine(routine, exercise):
            L10n.format("Routine “{1}” gives sets and reps for “{2}”, which it does not include.", routine, exercise)
        case let .rewritesPastBlock(name):
            L10n.format("The plan changes “{1}”, a block that has already ended.", name)
        case let .overlappingBlocks(first, second):
            L10n.format("“{1}” would end after “{2}” starts.", first, second)
        default:
            ""
        }
    }

    /// The same explanation the Plan screen gives for this run (ADR-0043).
    private func ceilingText(_ warning: SessionCeiling.Warning) -> String {
        let format = format
        let kilometres = { (meters: Int) in format.number(Double(meters) / 1_000, maxFractionDigits: 1) }
        let increase = SessionCeiling.Settings().increaseFraction.formatted(.percent.locale(format.locale))
        return warning.isEstimated
            ? L10n.format(
                "At your recent pace this is about {1} km, more than {2} over your longest run of the previous 30 days "
                    + "({3} km). Single runs past that were linked to more overuse injuries.",
                kilometres(warning.plannedMeters), increase, kilometres(warning.longestMeters)
            )
            : L10n.format(
                "{1} km is more than {2} over your longest run of the previous 30 days ({3} km). Single runs past "
                    + "that were linked to more overuse injuries.",
                kilometres(warning.plannedMeters), increase, kilometres(warning.longestMeters)
            )
    }
}
