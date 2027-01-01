import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// The two prepared versions of a routine awaiting the athlete's choice.
public struct RoutinePreview: Identifiable {
    public var id: UUID { routine.id }
    public var name: String { routine.name }
    public let reason: String
    public var isLightChoice = false
    var adaptedCap: Double?
    public var guidance: String? {
        guard case .returnAfterBreak = adjustment else { return nil }
        let evidence = StrengthReturnOption.evidence
        return L10n.format("A starting option, not a validated return protocol. Adjust to how you feel. ({1})",
                           evidence.level.displayName)
    }
    public let original: [ExerciseRow]
    public let adapted: [ExerciseRow]

    public var originalPairs: [PairRow] { pairRows(originalDrafts) }
    public var pairingNotice: String? { adaptedPairs.count < routine.pairs.count ? PairingText.removed : nil }
    public var adaptedPairs: [PairRow] { pairRows(adaptedDrafts) }

    private func pairRows(_ drafts: [DraftExercise]) -> [PairRow] {
        let names = Dictionary(drafts.map { ($0.exercise.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return routine.pairs.compactMap { pair in
            guard let firstExercise = drafts.first(where: { $0.exercise.id == pair.first }),
                let secondExercise = drafts.first(where: { $0.exercise.id == pair.second })
            else { return nil }
            return PairRow.make(
                pair, names: names, firstCount: firstExercise.workingSets.count,
                secondCount: secondExercise.workingSets.count)
        }
    }

    let routine: Routine
    let originalDrafts: [DraftExercise]
    let adaptedDrafts: [DraftExercise]
    let adjustment: WorkoutDose
    let originalDose: WorkoutDose
    let rotationRPECap: Double?
    let rotationCap: RotationAdjustment.Outcome?
    let startsFromRotationHistory: Bool

    public struct ExerciseRow: Identifiable {
        public let id: UUID
        public let name: String
        public let sets: [String]
        public var explanation: String?
    }

    static func row(
        for exercise: DraftExercise, format: Format
    ) -> ExerciseRow {
        let sets = exercise.workingSets.enumerated().map { index, set in
            RoutineExerciseTargets.SetValues(
                weightKg: set.weightKg, reps: set.reps, durationSeconds: set.durationSeconds,
                distanceMeters: set.distanceMeters,
                targetRPE: exercise.target.sets.indices.contains(index) ? exercise.target.sets[index].targetRPE : nil
            )
        }
        let cap = exercise.target.reasons.last { reason in
            switch reason {
            case .lightEffortCap, .rotationEffortCap, .deloadWeek: true
            default: false
            }
        }
        let constraint = cap ?? exercise.target.reasons.last { reason in
            switch reason {
            case .strengthMaintenance, .plannedWeek, .returnSession:
                true
            default: false
            }
        }
        let context = ReasonContext(exercise: exercise.exercise, target: exercise.target, scheme: exercise.scheme,
                                    format: format, effortScale: exercise.effortScale)
        return ExerciseRow(id: exercise.exercise.id, name: exercise.name,
                           sets: RoutinePrescriptionText.lines(sets, effortScale: exercise.effortScale, format: format),
                           explanation: constraint?.instruction(context))
    }
}

typealias WorkoutDose = RoutineSessionDose
