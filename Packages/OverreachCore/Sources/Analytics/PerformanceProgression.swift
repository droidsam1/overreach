import Domain

/// Time and distance targets are kept out of the repetition-based strength engine.
public enum PerformanceProgression {
    public static let evidence = EvidenceReference(key: "performance-progression", level: .heuristic)

    public static func latest(
        exerciseID: Exercise.ID, sessions: [StrengthSession]
    ) -> [WorkoutSet] {
        let eligible = sessions.sorted { $0.startedAt > $1.startedAt }
        for session in eligible {
            let sets = session.entries
                .filter { $0.exerciseID == exerciseID && $0.countsForProgression }
                .flatMap(\.sets)
                .filter { $0.hasComparableExecution && ($0.kind == .working || $0.kind == .failure) }
            guard !sets.isEmpty else { continue }
            return sets
        }
        return []
    }

    /// Build hold duration in small steps after a manageable set. At one minute repeat and consider a harder variation.
    /// - Parameter start: the routine's timed sets (`RoutineHold`), used until the first hold is logged.
    public static func holds(previous: [WorkoutSet], mayProgress: Bool = true, start: RoutineHold? = nil) -> [Double] {
        let holds = previous.filter { isPositive($0.durationSeconds) }
        guard !holds.isEmpty else {
            guard let start, start.sets > 0, start.seconds > 0 else { return [20, 20, 20] }
            return Array(repeating: Double(start.seconds), count: start.sets)
        }
        return holds.map { set in
            let seconds = set.durationSeconds ?? 20
            guard mayProgress, seconds < 60, hasRoomToProgress(set) else { return seconds }
            return min(60, seconds + 5)
        }
    }

    /// Progress at the same duration (distance) or same distance (time) only after a manageable completed interval.
    public static func intervals(previous: [WorkoutSet], mayProgress: Bool = true) -> [WorkoutSet] {
        previous.filter { isPositive($0.durationSeconds) || isPositive($0.distanceMeters) }.map { set in
            var duration = isPositive(set.durationSeconds) ? set.durationSeconds : nil
            var distance = isPositive(set.distanceMeters) ? set.distanceMeters : nil
            if mayProgress, hasRoomToProgress(set) {
                if let meters = distance {
                    distance = max(meters, (meters * 1.02).rounded())
                } else if let seconds = duration {
                    duration = max(seconds, (seconds * 1.02).rounded())
                }
            }
            return WorkoutSet(weightKg: set.weightKg, durationSeconds: duration, distanceMeters: distance)
        }
    }

    private static func isPositive(_ value: Double?) -> Bool {
        guard let value else { return false }
        return value.isFinite && value > 0
    }

    private static func hasRoomToProgress(_ set: WorkoutSet) -> Bool {
        set.kind == .working && (1...7).contains(set.rpe ?? 0)
    }
}
