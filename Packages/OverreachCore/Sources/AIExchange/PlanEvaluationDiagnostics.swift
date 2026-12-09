import Analytics
import Domain

extension PlanEvaluation.Diagnostic {
    init(_ issue: PlanIssue) {
        let identity: (String, String) = switch issue {
        case let .unreadable(failure): Self.identity(failure)
        case .empty: ("empty", "$")
        case let .unnamedRoutine(index): ("unnamedRoutine", "routines[\(index)].name")
        case let .missingExercise(index): ("missingExercise", "exerciseSettings[\(index)].exercise")
        case let .invalidValue(field, _, _): ("invalidValue", field)
        case let .needsHybridGoal(field): ("needsHybridGoal", field)
        case let .completedRun(field): ("completedRun", field)
        default: Self.referenceIdentity(issue)
        }
        self.init(identity.0, identity.1, PlanImporter.explanation(of: issue))
    }

    private static func referenceIdentity(_ issue: PlanIssue) -> (String, String) {
        switch issue {
        case .emptyRoutine: ("emptyRoutine", "routines")
        case .duplicateRoutine: ("duplicateRoutine", "routines")
        case .unknownExercise: ("unknownExercise", "$")
        case .unknownRoutine: ("unknownRoutine", "blocks")
        case .prescriptionOutsideRoutine: ("prescriptionOutsideRoutine", "routines")
        case .unknownRun: ("unknownRun", "runs")
        case .duplicateRun: ("duplicateRun", "runs")
        case .rewritesPastBlock: ("rewritesPastBlock", "blocks")
        case .overlappingBlocks: ("overlappingBlocks", "blocks")
        default: ("invalidPlan", "$")
        }
    }

    init(_ warning: PlanWarning) {
        let correction = PlanImporter.explanation(of: warning)
        switch warning {
        case let .ignoredField(path):
            self.init("ignoredField", path, correction)
        case .unreducedDeload:
            self.init("unreducedDeload", "blocks", correction, evidence: PlanWorkload.deloadEvidence)
        case .sessionDuration:
            self.init("sessionDuration", "routines", correction, evidence: PlanWorkload.timeEvidence)
        case .weeklyVolume:
            self.init("weeklyVolume", "blocks", correction, evidence: PlanWorkload.volumeEvidence)
        case let .runOverSessionCeiling(day, _):
            self.init("runOverSessionCeiling", "schedule[\(day)]", correction, evidence: SessionCeiling.evidence)
        case let .hardRunAfterLegStrength(day):
            self.init("hardRunAfterLegStrength", "schedule[\(day)]", correction, evidence: ConcurrentFatigue.evidence)
        case .runSessionNotPlaced:
            self.init("runSessionNotPlaced", "blocks", correction)
        case let .runStructureOverDuration(day, _, _):
            self.init("runStructureOverDuration", "schedule[\(day)]", correction)
        case let .runStructureOverDistance(day, _, _):
            self.init("runStructureOverDistance", "schedule[\(day)]", correction)
        }
    }

    private static func identity(_ failure: PlanMessageReader.Failure) -> (String, String) {
        switch failure {
        case .noJSON: ("noJSON", "$")
        case .notAPlan: ("unsupportedFormat", "format")
        case .newerVersion: ("newerVersion", "version")
        case .unsupportedVersion: ("unsupportedVersion", "version")
        case .invalid: ("invalidJSON", "$")
        }
    }
}
