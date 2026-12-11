import Domain
import Foundation

/// A one-workout substitute based on estimated demand at the prescribed effort.
public struct EquipmentLoadAlternative: Hashable, Sendable {
    public let sets: [PlannedSet]
    public let changesDemand: Bool

    public init(sets: [PlannedSet], changesDemand: Bool) {
        self.sets = sets
        self.changesDemand = changesDemand
    }

    public init?(sets: [PlannedSet], scheme: ProgressionScheme, availableKg: Double) {
        guard availableKg.isFinite, availableKg > 0, !sets.isEmpty else { return nil }
        var changesDemand = false
        var adjusted: [PlannedSet] = []
        for set in sets {
            guard let plannedKg = set.weightKg, plannedKg > 0,
                  let fraction = LoadPrescription.fractionOfOneRepMax(reps: set.reps, rpe: set.targetRPE)
            else { return nil }
            let estimatedMax = plannedKg / fraction
            let requiredReps = 30 * (estimatedMax / availableKg - 1)
                - LoadPrescription.repsInReserve(rpe: set.targetRPE)
            var reps = set.reps
            if case let .doubleProgression(_, minimum, maximum, _) = scheme {
                let lower = Double(max(1, min(minimum, maximum)))
                let upper = Double(max(1, max(minimum, maximum)))
                let nearest = ceil(requiredReps - 0.5)
                reps = Int(exactly: min(upper, max(lower, nearest))) ?? max(minimum, maximum)
                if nearest < lower || nearest > upper { changesDemand = true }
            } else if abs(requiredReps - Double(reps)) > 0.5 {
                changesDemand = true
            }
            adjusted.append(PlannedSet(weightKg: availableKg, reps: reps, targetRPE: set.targetRPE))
        }
        self.sets = adjusted
        self.changesDemand = changesDemand
    }
}
