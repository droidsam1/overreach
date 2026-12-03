import AIExchange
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
        case let .runLongerThanRecent(day, value, longest, isDistance):
            runText(day: day, value: value, longest: longest, isDistance: isDistance)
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
        case .unnamedRoutine, .emptyRoutine, .duplicateRoutine, .unknownRoutine, .prescriptionOutsideRoutine:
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

    private func runText(day: CalendarDay, value: Int, longest: Int, isDistance: Bool) -> String {
        guard isDistance else {
            return L10n.format(
                "The run on {1} lasts {2} min, over 1.1 times the longest run of the 30 days before it ({3} min).",
                date(day), value, longest
            )
        }
        return L10n.format(
            "The run on {1} is {2} km, over 1.1 times the longest run of the 30 days before it ({3} km).",
            date(day), format.number(Double(value) / 1_000, maxFractionDigits: 2),
            format.number(Double(longest) / 1_000, maxFractionDigits: 2)
        )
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
        default:
            ""
        }
    }
}
