import Foundation

extension TrainingBlock {
    public enum RoutineVariantReason: String, Codable, Sendable {
        case deload, returnAfterDeload, returnAfterBreak
    }

    /// An explicitly planned session adaptation, retaining the routine's identity and rotation slot.
    public struct RoutineVariant: Hashable, Codable, Sendable {
        public var routineID: UUID
        public var reason: RoutineVariantReason
        public var exercises: [ExerciseOverride]

        public init(routineID: UUID, reason: RoutineVariantReason, exercises: [ExerciseOverride]) {
            self.routineID = routineID
            self.reason = reason
            self.exercises = exercises
        }
    }

    public struct ExerciseOverride: Hashable, Codable, Sendable {
        public var exerciseID: UUID
        public var workingSets: Int?
        public var reps: Int?
        public var targetRPE: Double?
        public var omitted: Bool?

        public init(exerciseID: UUID, workingSets: Int? = nil, reps: Int? = nil,
                    targetRPE: Double? = nil, omitted: Bool? = nil) {
            self.exerciseID = exerciseID
            self.workingSets = workingSets
            self.reps = reps
            self.targetRPE = targetRPE
            self.omitted = omitted
        }
    }
}
