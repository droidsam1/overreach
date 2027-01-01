import Domain
import Foundation

extension PlanImporter {
    static let variantSetRange = 1...20
    static let variantRepRange = 1...100
    static let variantRPERange = 5.0...10.0

    struct VariantReferences {
        let allowed: Set<UUID>
        let routines: RoutineIndex
        let exercises: ExerciseLookup
    }

    static func routineVariants(
        _ proposals: [PlanMessage.RoutineVariantProposal], references: VariantReferences,
        field: String, issues: inout [PlanIssue]
    ) -> [TrainingBlock.RoutineVariant] {
        if proposals.isEmpty {
            issues.append(.invalidValue(field: field, value: "empty", expected: "at least one routine variant"))
        }
        var seen = Set<UUID>()
        return proposals.enumerated().compactMap { index, proposal in
            let path = "\(field)[\(index)]"
            let before = issues.count
            guard let reference = proposal.routine, let id = references.routines.id(for: reference),
                  references.allowed.contains(id), let routine = references.routines.routine(id: id) else {
                issues.append(.invalidValue(field: "\(path).routine", value: proposal.routine ?? "missing",
                                            expected: "a routine in this block"))
                return nil
            }
            if !seen.insert(id).inserted {
                issues.append(.invalidValue(field: "\(path).routine", value: reference,
                                            expected: "one variant per routine per week"))
            }
            guard let reason = proposal.reason.flatMap(TrainingBlock.RoutineVariantReason.init(rawValue:)),
                  reason != .volumeExperiment else {
                issues.append(.invalidValue(field: "\(path).reason", value: proposal.reason ?? "missing",
                                            expected: "deload, returnAfterDeload or returnAfterBreak"))
                return nil
            }
            let overrides = exerciseOverrides(proposal.exercises ?? [], of: routine, lookup: references.exercises,
                                              field: "\(path).exercises", issues: &issues)
            guard before == issues.count else { return nil }
            return .init(routineID: id, reason: reason, exercises: overrides)
        }
    }

    private static func exerciseOverrides(
        _ proposals: [PlanMessage.ExerciseOverrideProposal], of routine: Routine, lookup: ExerciseLookup,
        field: String, issues: inout [PlanIssue]
    ) -> [TrainingBlock.ExerciseOverride] {
        if proposals.isEmpty {
            issues.append(.invalidValue(field: field, value: "empty", expected: "at least one exercise override"))
            return []
        }
        let members = Set(routine.exerciseIDs)
        var seen = Set<UUID>()
        let overrides: [TrainingBlock.ExerciseOverride] = proposals.enumerated().compactMap { index, proposal in
            let path = "\(field)[\(index)]"
            var unchecked: [PlanIssue] = []
            guard let name = proposal.exercise, let exercise = lookup.resolve(name, issues: &unchecked),
                  members.contains(exercise.id) else {
                issues.append(.invalidValue(field: "\(path).exercise", value: proposal.exercise ?? "missing",
                                            expected: "an exercise in this routine"))
                return nil
            }
            if !seen.insert(exercise.id).inserted {
                issues.append(.invalidValue(field: "\(path).exercise", value: name,
                                            expected: "one override per exercise"))
            }
            checkOverride(proposal, isTimed: routine.hold(for: exercise.id) != nil ||
                          exercise.effectiveProgressionProfile == .isometric ||
                          exercise.effectiveProgressionProfile == .conditioning, field: path, issues: &issues)
            return .init(exerciseID: exercise.id, workingSets: proposal.workingSets, reps: proposal.reps,
                         targetRPE: proposal.targetRPE, omitted: proposal.omitted)
        }
        let omissions = Set(overrides.filter { $0.omitted == true }.map(\.exerciseID))
        if members.isSubset(of: omissions) {
            issues.append(.invalidValue(field: field, value: "all exercises omitted",
                                        expected: "at least one exercise remaining in the routine"))
        }
        return overrides
    }

    private static func checkOverride(
        _ proposal: PlanMessage.ExerciseOverrideProposal, isTimed: Bool, field: String, issues: inout [PlanIssue]
    ) {
        check(proposal.workingSets, variantSetRange, "\(field).workingSets", &issues)
        check(proposal.reps, variantRepRange, "\(field).reps", &issues)
        check(proposal.targetRPE, variantRPERange, "\(field).targetRPE", &issues)
        let hasTargets = proposal.workingSets != nil || proposal.reps != nil || proposal.targetRPE != nil
        if proposal.omitted == true, hasTargets {
            issues.append(.invalidValue(field: "\(field).omitted", value: "true",
                                        expected: "omission without workingSets, reps or targetRPE"))
        } else if proposal.omitted != true, !hasTargets {
            issues.append(.invalidValue(field: field, value: "no change",
                                        expected: "workingSets, reps, targetRPE or omitted true"))
        }
        if isTimed, proposal.reps != nil || proposal.targetRPE != nil {
            issues.append(.invalidValue(field: field, value: "reps or targetRPE for a timed exercise",
                                        expected: "only workingSets or omission for timed exercises"))
        }
    }
}
