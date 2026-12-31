import Domain
import Foundation

/// Why a session with working sets of an exercise gives no progression exposure.
public enum ExposureExclusion: String, CaseIterable, Sendable {
    /// The session has rep sets, but the app left the exercise out (`countsForProgression` is false).
    case markedNotCounting
    /// No working or failure set with reps, such as timed, distance or drop sets; wins over the flag.
    case noRepSets
    /// Working sets were explicitly marked as using a different execution standard.
    case differentExecutionStandard
}

extension ExerciseExposure {
    /// Sessions with working sets of `exerciseID` that `history(of:in:)` leaves out, counted by reason. Each such
    /// session counts once, so these and the history add up to the sessions with working sets.
    public static func excludedSessions(
        of exerciseID: UUID, in sessions: [StrengthSession]
    ) -> [ExposureExclusion: Int] {
        sessions.reduce(into: [:]) { result, session in
            let sets = session.entries.filter { $0.exerciseID == exerciseID }.flatMap(\.sets)
            guard sets.contains(where: \.isWorking), history(of: exerciseID, in: [session]).isEmpty else { return }
            // Sets that would give an exposure if they counted were left out by the flag alone.
            let usable = !ExerciseExposure(date: session.startedAt, sets: sets).sets.isEmpty
            let changed = sets.contains { !$0.hasComparableExecution
                && ($0.kind == .working || $0.kind == .failure) && ($0.reps ?? 0) > 0 }
            let fallback: ExposureExclusion = changed ? .differentExecutionStandard : .noRepSets
            let reason: ExposureExclusion = usable ? .markedNotCounting : fallback
            result[reason, default: 0] += 1
        }
    }
}

extension WorkoutSet {
    /// Explicit changes of execution cannot be compared to the standard lift.
    public var hasComparableExecution: Bool { differentExecutionStandard != true }
}
