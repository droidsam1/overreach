import Domain
import Foundation

/// Optional exercise-specific strength review. EvidenceReference: `priority-exercise-order`.
public enum PriorityExerciseOrder {
    public struct Proposal: Hashable, Sendable {
        public let original: Routine
        public let proposed: Routine
        public let priorityIDs: [UUID]
        public let reasons: [EvidenceReference]
    }

    /// Unknown order or intentional earlier work suppresses the suggestion. The caller must ask the user;
    /// exercise names cannot establish whether work is power, skill, warm-up or deliberately ordered.
    public static func assess(
        routine: Routine, goal: TrainingGoal?, orderIsKnown: Bool = true,
        earlierWorkCanMove: Bool = false
    ) -> Proposal? {
        guard orderIsKnown, earlierWorkCanMove, routine.effectiveKind == .strength,
              let goal, goal.kind == .strength else { return nil }
        let priorities = Set(goal.priorityLifts)
        let present = routine.exerciseIDs.filter { priorities.contains($0) }
        guard !present.isEmpty else { return nil }
        // Stable partition: competing priorities keep their relative order; so does all other work.
        let order = present + routine.exerciseIDs.filter { !priorities.contains($0) }
        guard order != routine.exerciseIDs else { return nil }
        var proposed = routine
        proposed.setExercises(order)
        return Proposal(original: routine, proposed: proposed, priorityIDs: present, reasons: [
            EvidenceReference(key: "priority-exercise-order", level: .moderate),
            EvidenceReference(key: "priority-order-trigger", level: .heuristic),
        ])
    }
}
