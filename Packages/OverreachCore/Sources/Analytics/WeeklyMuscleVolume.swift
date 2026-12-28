import Domain
import Foundation

extension MuscleBalance {
    /// Effective fractional volume for the last complete calendar week.
    public struct WeeklyMuscleVolume: Hashable, Sendable {
        public let muscle: MuscleGroup
        public let start: Date
        public let end: Date
        public let sets: Double

        /// Requires history reaching the start of the week and an unambiguous primary target.
        /// Missing effort counts as working volume, consistent with StrengthMetrics.
        public static func forLift(
            _ exerciseID: UUID, sessions: [StrengthSession], exercises: [UUID: Exercise],
            now: Date, calendar: Calendar = .current
        ) -> Self? {
            guard let target = exercises[exerciseID], target.primaryMuscles.count == 1,
                  let muscle = target.primaryMuscles.first, !muscle.isLegacyAggregate,
                  let currentWeek = calendar.dateInterval(of: .weekOfYear, for: now),
                  let previousWeek = calendar.dateInterval(
                    of: .weekOfYear, for: currentWeek.start.addingTimeInterval(-1)
                  )
            else { return nil }
            let start = previousWeek.start

            let completed = sessions.filter { $0.isCompleted(through: now) }
            guard completed.contains(where: {
                $0.startedAt <= start && $0.entries.contains { $0.sets.contains(where: \.isWorking) }
            }) else { return nil }

            var volume = SessionVolume()
            for session in completed where session.startedAt >= start && session.startedAt < currentWeek.start {
                for entry in session.entries {
                    let count = StrengthMetrics.effectiveSetCount(in: entry.sets)
                    volume.record(count, of: exercises[entry.exerciseID])
                }
            }
            guard !volume.hasUnmappedSets, !volume.ambiguousMuscles.contains(muscle) else { return nil }
            return Self(muscle: muscle, start: start, end: currentWeek.start, sets: volume.fractionalSets[muscle] ?? 0)
        }
    }
}

extension LiftStatus {
    /// Volume is an independent input for future advice; stall detection remains unchanged.
    public func weeklyMuscleVolume(
        index: ExposureIndex, exercises: [UUID: Exercise], now: Date, calendar: Calendar = .current
    ) -> MuscleBalance.WeeklyMuscleVolume? {
        MuscleBalance.WeeklyMuscleVolume.forLift(
            exerciseID, sessions: index.sessions, exercises: exercises, now: now, calendar: calendar
        )
    }
}
