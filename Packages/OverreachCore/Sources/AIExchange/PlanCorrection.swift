import Analytics
import Domain
import Foundation

// MARK: - Correction for the AI

extension PlanImporter {
    /// Stable, user-readable diagnostics for tools that validate plans without an app preview.
    public static func explanations(for issues: [PlanIssue]) -> [String] {
        issues.map(explanation(of:))
    }

    /// Stable, user-readable warnings for tools that validate plans without an app preview.
    public static func explanations(for warnings: [PlanWarning]) -> [String] {
        warnings.map(explanation(of:))
    }

    /// The text the user pastes back into the chat to get a fixed reply. English, for the AI. With only warnings,
    /// it asks to remove the ignored fields.
    public static func correctionPrompt(for issues: [PlanIssue], warnings: [PlanWarning] = []) -> String {
        var lines: [String] = []
        if issues.isEmpty {
            lines.append("Overreach can import your plan (overreach.plan). Please review these warnings and "
                + "send the whole revised JSON:")
        } else {
            lines.append("Overreach could not import your plan (overreach.plan). Please fix these problems and "
                + "send the whole JSON again:")
            lines += issues.map { "- " + explanation(of: $0) }
            if !warnings.isEmpty {
                lines.append("Also review these warnings:")
            }
        }
        lines += warnings.map { "- " + explanation(of: $0) }
        lines.append("The reply must validate against the overreach.plan v2 JSON Schema: \(PlanMessage.schemaURL)")
        lines.append("Use exercise names exactly as listed in the \"catalog\" of my Overreach context.")
        return lines.joined(separator: "\n")
    }

    static func explanation(of warning: PlanWarning) -> String {
        switch warning {
        case let .ignoredField(path): "\(path) is not part of the format and was ignored."
        case let .unreducedDeload(block):
            "Deload \"\(block)\" does not reduce weekly working sets or average RPE versus the previous block."
        case let .sessionDuration(routine, minutes, limit):
            "Routine \"\(routine)\" takes about \(minutes) minutes including rests, "
                + "above the \(limit)-minute limit."
        case let .weeklyVolume(block, muscle, sets, guide):
            "Block \"\(block)\" reaches \(sets) weekly fractional sets for \(muscle.rawValue), "
                + "above the \(guide)-set guide."
        case let .runOverSessionCeiling(day, ceiling):
            "The run on \(day) is about \(ceiling.plannedMeters) m, more than 10% over the longest session of the 30 "
                + "days before it (\(ceiling.longestMeters) m); keep it at or under \(ceiling.ceilingMeters) m."
        case let .hardRunAfterLegStrength(day):
            "The hard run on \(day) follows leg strength the day before; residual leg fatigue can lower its quality. "
                + "Move one of them, or set avoidDayAfterLowerBody on the run session."
        case let .runSessionNotPlaced(block, session, week):
            "Run session \"\(session)\" of block \"\(block)\" found no day in week \(week): loosen its spacing or "
                + "plan fewer runs that week."
        case let .runStructureOverDuration(day, structureMinutes, durationMinutes):
            "The run on \(day) has a structure of \(structureMinutes) minutes (warm-up, repetitions, recovery, "
                + "cool-down) but a durationMinutes of \(durationMinutes); make them agree."
        case let .runStructureOverDistance(day, structureMeters, distanceMeters):
            "The run on \(day) has repetitions that add up to \(structureMeters) m but a distanceMeters of "
                + "\(distanceMeters); make them agree."
        }
    }

    static func explanation(of issue: PlanIssue) -> String {
        switch issue {
        case let .unreadable(failure):
            explanation(of: failure)
        case .empty:
            "There are no routines, exercise settings, blocks, goal or runs."
        case let .unknownExercise(name, closest):
            "\"\(name)\" is not in the catalog" + (closest.map { "; the closest is \"\($0)\"" } ?? "") + "."
        case let .missingExercise(index):
            "exerciseSettings[\(index)] does not say which exercise."
        case let .invalidValue(field, value, expected):
            "\(field) is \(value); expected \(expected)."
        case .unnamedRoutine, .emptyRoutine, .duplicateRoutine, .unknownRoutine, .prescriptionOutsideRoutine,
             .rewritesPastBlock, .overlappingBlocks:
            routineExplanation(of: issue)
        case .needsHybridGoal, .completedRun, .unknownRun, .duplicateRun:
            runExplanation(of: issue)
        }
    }

    private static func explanation(of failure: PlanMessageReader.Failure) -> String {
        switch failure {
        case .noJSON:
            "I could not find a JSON code block in your reply."
        case let .notAPlan(format):
            "The JSON has format \"\(format ?? "none")\"; it must be \"overreach.plan\"."
        case let .newerVersion(version), let .unsupportedVersion(version):
            "The JSON has version \(version); use version \(PlanMessage.currentVersion)."
        case let .invalid(detail):
            "The JSON could not be read: \(detail)."
        }
    }

    private static func runExplanation(of issue: PlanIssue) -> String {
        switch issue {
        case let .completedRun(field):
            "\(field) changes a run that is already completed; leave it out."
        case let .unknownRun(id):
            "There is no planned run with id \"\(id)\" to remove."
        case let .duplicateRun(id):
            "Two runs use \"\(id)\"."
        case let .needsHybridGoal(field):
            "\(field) needs a hybrid goal: set goal.kind to \"hybrid\"."
        default:
            ""
        }
    }

    private static func routineExplanation(of issue: PlanIssue) -> String {
        switch issue {
        case let .unnamedRoutine(index):
            "routines[\(index)] has no name."
        case let .emptyRoutine(name):
            "Routine \"\(name)\" has no exercises."
        case let .duplicateRoutine(id):
            "Two routines use the id \"\(id)\"."
        case let .unknownRoutine(name):
            "Block routine \"\(name)\" is not the id or name of a routine in this plan or in my routines."
        case let .prescriptionOutsideRoutine(routine, exercise):
            "Routine \"\(routine)\" has a prescription for \"\(exercise)\", which is not one of its exercises."
        case let .rewritesPastBlock(name):
            "Block \"\(name)\" has already ended and cannot change; start the plan on or after today's block."
        case let .overlappingBlocks(first, second):
            "Block \"\(first)\" would end after block \"\(second)\" starts; shorten it or move the plan."
        default:
            ""
        }
    }
}
