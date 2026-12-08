/// The latest accepted week re-plan. Undo stays available while its schedules are still current.
public struct WeekReplanUndo: Hashable, Codable, Sendable {
    private let before: TrainingGoal
    private let after: TrainingGoal

    public init(before: TrainingGoal, after: TrainingGoal) {
        self.before = before
        self.after = after
    }

    public func applies(to goal: TrainingGoal?) -> Bool {
        guard let goal else { return false }
        return goal.scheduledRuns == after.scheduledRuns && goal.scheduledStrength == after.scheduledStrength
    }

    public func restoring(_ goal: TrainingGoal) -> TrainingGoal {
        var restored = goal
        restored.restoreSchedules(from: before)
        return restored
    }
}
