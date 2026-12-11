import Analytics
import Domain

/// Composes the current goal with the routine the user is editing. No profile means no conclusion.
public enum RoutineOrderReview {
    public static func assess(
        routine: Routine, profiles: (any ProfileRepository)?, earlierWorkCanMove: Bool
    ) async -> PriorityExerciseOrder.Proposal? {
        guard let profiles, let profile = try? await profiles.profile() else { return nil }
        return PriorityExerciseOrder.assess(
            routine: routine, goal: profile.goal, earlierWorkCanMove: earlierWorkCanMove
        )
    }
}
