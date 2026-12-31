import Foundation

/// Qualitative descriptions of a standard execution. These do not predict growth or fatigue.
public struct ReviewedMovement: Equatable, Sendable {
    public enum Action: Sendable { case hipExtension, kneeExtension, shoulderHorizontalAdduction, elbowExtension
        case shoulderExtension, scapularRetraction, elbowFlexion }
    public enum Stability: Sendable { case standingUnsupported, benchSupported, seatedFeetBraced }
    public enum Range: Sendable { case depthDependent, hipHinge, chestToArmExtension, reachToTorso, elbowArc }
    /// Qualitative changes in external joint demand during a conventional repetition.
    public enum Loading: Sendable {
        case depthAndTrunkDependent, hipLeverageDependent, pressLeverageDependent
        case forearmHorizontalPeak, cableDirectionDependent
    }
    public let actions: [Action]
    /// Specific regional emphasis cannot be inferred from a catalog label.
    public let region: MuscleGroup?
    public let stability: Stability
    public let range: Range
    public let loading: Loading
    public let basis: String
}

extension ExerciseCatalog {
    /// Returns reviewed descriptors only for unchanged built-in definitions.
    public static func reviewedMovement(for exercise: Exercise) -> ReviewedMovement? {
        guard !exercise.isCustom, let original = self.exercise(withID: exercise.id),
              exercise.name == original.name,
              exercise.primaryMuscles == original.primaryMuscles,
              exercise.secondaryMuscles == original.secondaryMuscles,
              exercise.equipment == original.equipment,
              exercise.movementPattern == original.movementPattern else { return nil }
        return reviewedMovements[exercise.id]
    }

    private static let reviewedMovements: [UUID: ReviewedMovement] = {
        let entries: [(String, ReviewedMovement)] = [
            ("Squat (Barbell)", ReviewedMovement(
                actions: [.kneeExtension, .hipExtension], region: nil,
                stability: .standingUnsupported, range: .depthDependent,
                loading: .depthAndTrunkDependent,
                basis: "squat-biomechanics"
            )),
            ("Romanian Deadlift (Barbell)", ReviewedMovement(
                actions: [.hipExtension], region: nil,
                stability: .standingUnsupported, range: .hipHinge,
                loading: .hipLeverageDependent,
                basis: "lifting-biomechanics"
            )),
            ("Bench Press (Barbell)", ReviewedMovement(
                actions: [.shoulderHorizontalAdduction, .elbowExtension], region: nil,
                stability: .benchSupported, range: .chestToArmExtension,
                loading: .pressLeverageDependent,
                basis: "lifting-biomechanics"
            )),
            ("Seated Row (Cable)", ReviewedMovement(
                actions: [.shoulderExtension, .scapularRetraction, .elbowFlexion], region: nil,
                stability: .seatedFeetBraced, range: .reachToTorso,
                loading: .cableDirectionDependent,
                basis: "joint-actions"
            )),
            ("Bicep Curl (Dumbbell)", ReviewedMovement(
                actions: [.elbowFlexion], region: nil,
                stability: .standingUnsupported, range: .elbowArc,
                loading: .forearmHorizontalPeak,
                basis: "joint-actions"
            )),
            ("Triceps Pushdown (Cable - Straight Bar)", ReviewedMovement(
                actions: [.elbowExtension], region: nil,
                stability: .standingUnsupported, range: .elbowArc,
                loading: .cableDirectionDependent,
                basis: "joint-actions"
            )),
        ]
        return Dictionary(uniqueKeysWithValues: entries.map { name, detail in
            (UUID.stable("builtin-exercise|\(name)"), detail)
        })
    }()
}
