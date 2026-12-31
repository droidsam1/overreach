import Domain
import Foundation

/// One session's work on one exercise: the straight working sets (no warm-ups, no drop sets), in order.
public struct ExerciseExposure: Hashable, Sendable {
    public let date: Date
    public let sets: [WorkoutSet]
    let hasExcludedExecution: Bool
    /// Rep sets before execution filtering, preserving prescription positions.
    let originalRepSets: [WorkoutSet]
    let performedSetIDs: [Int: UUID]?
    let adjustedTargets: [RecordedExerciseTarget]
    /// The highest effort the recorded prescriptions asked for, when the session kept them.
    private(set) var prescribedRPE: Double?
    /// Completed reduced days since this exposure. They never count, except that clearly high effort on one can
    /// make the next target easier.
    private(set) var reducedDays: [ExerciseExposure] = []

    var usesDifferentEquipment: Bool { adjustedTargets.contains(where: \.differentEquipment) }

    public init(
        date: Date, sets: [WorkoutSet], adjustedTargets: [RecordedExerciseTarget] = [], comparableOnly: Bool = true,
        performedSetIDs: [Int: UUID]? = nil
    ) {
        self.date = date
        self.adjustedTargets = adjustedTargets
        self.performedSetIDs = performedSetIDs
        self.originalRepSets = sets.filter { ($0.kind == .working || $0.kind == .failure) && ($0.reps ?? 0) > 0 }
        self.hasExcludedExecution = sets.contains { !$0.hasComparableExecution
            && ($0.kind == .working || $0.kind == .failure) && ($0.reps ?? 0) > 0 }
        self.sets = sets.filter { set in
            (!comparableOnly || set.hasComparableExecution)
                && (set.kind == .working || set.kind == .failure) && (set.reps ?? 0) > 0
        }
    }

    /// Exposures of `exerciseID` across `sessions`, oldest first, with working sets only: warm-ups would shift
    /// set positions and the working weight. Entries marked as not counting for progression (left unfinished) and
    /// sessions without usable sets are skipped.
    public static func history(of exerciseID: UUID, in sessions: [StrengthSession]) -> [ExerciseExposure] {
        var result: [ExerciseExposure] = []
        for session in sessions.sorted(by: { $0.startedAt < $1.startedAt }) {
            let entries = session.entries.filter { $0.exerciseID == exerciseID && $0.countsForProgression }
            var exposure = ExerciseExposure(
                date: session.startedAt, sets: entries.flatMap(\.sets),
                adjustedTargets: entries.compactMap(\.targetForStallReview),
                performedSetIDs: entries.count == 1 ? entries.first?.recordedStrengthTarget?.performedSetIDs : nil
            )
            if !exposure.sets.isEmpty {
                exposure.prescribedRPE = entries.compactMap(\.recordedStrengthTarget)
                    .flatMap(\.sets).map(\.targetRPE).max()
                result.append(exposure)
                continue
            }
            // A rotation or light-day effort cap leaves the session out altogether.
            guard !result.isEmpty, session.rotationCap?.maximumRPE == nil else { continue }
            let reduced = ExerciseExposure(
                date: session.startedAt,
                sets: session.entries.filter { $0.exerciseID == exerciseID && $0.isCompletedReducedDay }
                    .flatMap(\.sets)
            )
            if !reduced.sets.isEmpty { result[result.count - 1].reducedDays.append(reduced) }
        }
        return result
    }

    /// The load used for most sets (ties go to the heavier load). 0 for bodyweight sets without load.
    public var workingWeightKg: Double {
        var counts: [Double: Int] = [:]
        for set in sets {
            counts[set.weightKg ?? 0, default: 0] += 1
        }
        let best = counts.max { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value < rhs.value
        }
        return best?.key ?? 0
    }

    /// Sets performed at `workingWeightKg`, in order.
    public var setsAtWorkingWeight: [WorkoutSet] {
        let weight = workingWeightKg
        return sets.filter { abs(($0.weightKg ?? 0) - weight) < 0.001 }
    }

    /// Best RPE-adjusted estimated 1RM among the sets (sets above 12 reps are ignored).
    public var bestEstimatedOneRepMax: Double? {
        bestEstimatedSet?.kg
    }

    var bestEstimatedSet: (kg: Double, set: WorkoutSet)? {
        sets.compactMap { set -> (kg: Double, set: WorkoutSet)? in
            guard set.hasComparableExecution, let weight = set.weightKg, let reps = set.reps,
                  let estimate = LoadPrescription.estimatedOneRepMax(weightKg: weight, reps: reps, rpe: set.rpe)
            else { return nil }
            return (estimate, set)
        }.max { $0.kg < $1.kg }
    }
}

extension ExerciseEntry {
    /// Left out only because it was a reduced day: every available prescribed set was done on the usual equipment.
    var isCompletedReducedDay: Bool {
        guard !countsForProgression, let target = recordedStrengthTarget, target.isReducedDay == true,
              !target.differentEquipment else { return false }
        let done = Set(sets.map(\.id))
        return target.sets.indices.allSatisfy { index in
            target.unavailableSetIndices.contains(index)
                || target.performedSetIDs?[index].map { done.contains($0) } == true
        }
    }

    var targetForStallReview: RecordedExerciseTarget? {
        if let recordedStrengthTarget, recordedStrengthTarget.startingSets != nil { return recordedStrengthTarget }
        return equipmentAdjustedTarget
    }
}
