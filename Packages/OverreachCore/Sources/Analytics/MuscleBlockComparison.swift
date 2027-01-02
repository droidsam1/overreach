import Domain
import Foundation

/// Descriptive comparisons of declared, completed blocks. No causal or optimal-dose inference.
public enum MuscleBlockComparison {
    public struct Block: Sendable {
        public let start: Date
        public let weeks: Int
        /// Week starts for which the caller has verified the training log is complete.
        public let coveredWeeks: Set<Date>
        public let context: String?
        public let plannedSessions: Int?
        public let runningKilometres: Double?
        public let recoveryNote: String?

        public init(start: Date, weeks: Int, coveredWeeks: Set<Date>, context: String?,
                    plannedSessions: Int? = nil, runningKilometres: Double? = nil, recoveryNote: String? = nil) {
            self.start = start
            self.weeks = weeks
            self.coveredWeeks = coveredWeeks
            self.context = context
            self.plannedSessions = plannedSessions
            self.runningKilometres = runningKilometres
            self.recoveryNote = recoveryNote
        }
    }

    /// Prespecified common load and effort band, with equipment and technique verified by the caller.
    public struct Match: Sendable {
        public let loadKg: Double
        public let effort: ClosedRange<Double>

        public init(loadKg: Double, effort: ClosedRange<Double>) {
            self.loadKg = loadKg
            self.effort = effort
        }
    }

    public struct Summary: Sendable {
        public let start: Date
        public let weeks: Int
        public let directWorkingSets: Double
        /// Primary sets count 1, secondary sets 0.5. Includes unrated working sets.
        public let fractionalSets: Double
        /// RPE >= 6 or unrated, following the existing effective-set convention.
        public let effectiveFractionalSets: Double
        /// Fractional sets with a recorded RPE of at least 6. Unrated sets are excluded.
        public let effortQualifiedSets: Double
        public var weeklyFractionalSets: Double { fractionalSets / Double(weeks) }
        public var weeklyEffectiveSets: Double { effectiveFractionalSets / Double(weeks) }
        public let completedSessions: Int
        public let plannedSessions: Int?
        public var adherence: Double? {
            guard let plannedSessions, plannedSessions > 0 else { return nil }
            return Double(completedSessions) / Double(plannedSessions)
        }
        public let runningKilometres: Double?
        public let recoveryNote: String?
        /// One best rep count per comparable session.
        public let reps: [Int]
        public var sampleCount: Int { reps.count }
        public var medianReps: Double? {
            guard !reps.isEmpty else { return nil }
            let sorted = reps.sorted()
            let middle = sorted.count / 2
            return sorted.count.isMultiple(of: 2)
                ? (Double(sorted[middle - 1]) + Double(sorted[middle])) / 2 : Double(sorted[middle])
        }
        public var repRange: ClosedRange<Int>? {
            guard let low = reps.min(), let high = reps.max() else { return nil }
            return low...high
        }
    }

    public enum Unavailable: String, Error, Sendable {
        case invalidTarget, invalidPeriod, incompleteCoverage, ambiguousMapping, changedContext, insufficientPerformance
    }

    public enum Outcome: Sendable {
        case compared(Summary, Summary)
        case unavailable(Unavailable)
    }

    public struct Query: Sendable {
        public let muscle: MuscleGroup
        public let anchor: UUID
        public let match: Match
        public let sessions: [StrengthSession]
        public let exercises: [UUID: Exercise]
        public let now: Date
        public let calendar: Calendar
        public let trialAligned: Bool

        public init(muscle: MuscleGroup, anchor: UUID, match: Match, sessions: [StrengthSession],
                    exercises: [UUID: Exercise], now: Date, calendar: Calendar, trialAligned: Bool = false) {
            self.muscle = muscle
            self.anchor = anchor
            self.match = match
            self.sessions = sessions
            self.exercises = exercises
            self.now = now
            self.calendar = calendar
            self.trialAligned = trialAligned
        }
    }

    /// Compare equal-length nonoverlapping blocks using complete calendar weeks. The anchor must be the same
    /// exercise ID in both blocks. Context identifies equipment and technique, and must be verified externally.
    public static func evaluate(_ first: Block, _ second: Block, query: Query) -> Outcome {
        let muscle = query.muscle
        let anchor = query.anchor
        let match = query.match
        let sessions = query.sessions
        let exercises = query.exercises
        let now = query.now
        let calendar = query.calendar
        guard let exercise = exercises[anchor], !exercise.needsMuscleMapping,
              exercise.primaryMuscles.contains(muscle), !muscle.isLegacyAggregate,
              match.loadKg.isFinite, match.loadKg > 0,
              match.effort.lowerBound >= 1, match.effort.upperBound <= 10
        else { return .unavailable(.invalidTarget) }
        guard let context = first.context, !context.isEmpty, context == second.context else {
            return .unavailable(.changedContext)
        }
        guard first.weeks > 0, first.weeks == second.weeks,
              let firstWeeks = weekStarts(first, calendar: calendar, trialAligned: query.trialAligned),
              let secondWeeks = weekStarts(second, calendar: calendar, trialAligned: query.trialAligned),
              let firstEnd = calendar.date(byAdding: .weekOfYear, value: first.weeks, to: first.start),
              let secondEnd = calendar.date(byAdding: .weekOfYear, value: second.weeks, to: second.start),
              firstEnd <= second.start, secondEnd <= now
        else { return .unavailable(.invalidPeriod) }
        guard Set(firstWeeks).isSubset(of: first.coveredWeeks),
              Set(secondWeeks).isSubset(of: second.coveredWeeks) else { return .unavailable(.incompleteCoverage) }

        let inPeriods = sessions.filter {
            ($0.startedAt >= first.start && $0.startedAt < firstEnd)
                || ($0.startedAt >= second.start && $0.startedAt < secondEnd)
        }
        guard inPeriods.allSatisfy({ session in
            session.isCompleted(through: now) && (session.endedAt.map { $0 >= session.startedAt } ?? true)
        })
        else { return .unavailable(.incompleteCoverage) }
        guard Set(inPeriods.map(\.id)).count == inPeriods.count else { return .unavailable(.ambiguousMapping) }
        let completed = ExposureIndex(sessions: inPeriods).sessions
        let sets = StrengthPerformance.recordedSets(in: completed, through: now)
        let left = summarize(first, end: firstEnd, query: query, sessions: completed, sets: sets)
        let right = summarize(second, end: secondEnd, query: query, sessions: completed, sets: sets)
        guard let left, let right else { return .unavailable(.ambiguousMapping) }
        guard left.sampleCount >= 2, right.sampleCount >= 2 else { return .unavailable(.insufficientPerformance) }
        return .compared(left, right)
    }

    private static func weekStarts(_ block: Block, calendar: Calendar, trialAligned: Bool) -> [Date]? {
        // Bound calendar arithmetic and allocation for malformed input.
        guard (1...104).contains(block.weeks),
              (trialAligned ? calendar.startOfDay(for: block.start)
                : calendar.dateInterval(of: .weekOfYear, for: block.start)?.start) == block.start else { return nil }
        let weeks = (0..<block.weeks).compactMap {
            calendar.date(byAdding: .weekOfYear, value: $0, to: block.start)
        }
        return weeks.count == block.weeks ? weeks : nil
    }

    private static func summarize(
        _ block: Block, end: Date, query: Query,
        sessions: [StrengthSession], sets: [StrengthPerformance.RecordedSet]
    ) -> Summary? {
        let muscle = query.muscle
        let anchor = query.anchor
        let match = query.match
        let exercises = query.exercises
        let inBlock = sessions.filter { $0.startedAt >= block.start && $0.startedAt < end }
        guard Set(inBlock.map(\.id)).count == inBlock.count else { return nil }
        var working = MuscleBalance.SessionVolume()
        var effective = MuscleBalance.SessionVolume()
        var qualified = MuscleBalance.SessionVolume()
        for session in inBlock {
            for entry in session.entries {
                let exercise = exercises[entry.exerciseID]
                working.record(entry.sets.filter(\.isWorking).count, of: exercise)
                effective.record(StrengthMetrics.effectiveSetCount(in: entry.sets), of: exercise)
                let rated = entry.sets.filter { $0.isWorking && ($0.rpe.map { $0 >= 6 && $0 <= 10 } ?? false) }
                qualified.record(rated.count, of: exercise)
            }
        }
        guard !working.hasUnmappedSets, !working.ambiguousMuscles.contains(muscle) else { return nil }
        let ids = Set(inBlock.filter { session in
            session.entries.filter { $0.exerciseID == anchor }.allSatisfy {
                $0.countsForProgression && $0.targetForReview?.differentEquipment != true
                    && $0.targetForReview?.isReducedDay != true
            } && session.rotationCap == nil
        }.map(\.id))
        let qualifying = sets.filter {
            ids.contains($0.sessionID) && $0.exerciseID == anchor && $0.isComparableForProgression
                && $0.source == .app && $0.kind != .dropSet
                && StrengthPerformance.sameLoad($0.weightKg, match.loadKg)
                && $0.rpe.map(match.effort.contains) == true
        }
        let best = Dictionary(grouping: qualifying, by: \.sessionID).values.compactMap { $0.max { $0.reps < $1.reps } }
            .sorted { ($0.date, $0.sessionID.uuidString) < ($1.date, $1.sessionID.uuidString) }
        let source = Set(best.map(\.source))
        guard source.count <= 1 else { return nil }
        let completedCount = inBlock.filter { $0.entries.contains { $0.sets.contains(where: \.isWorking) } }.count
        return Summary(start: block.start, weeks: block.weeks, directWorkingSets: working.directSets[muscle] ?? 0,
                       fractionalSets: working.fractionalSets[muscle] ?? 0,
                       effectiveFractionalSets: effective.fractionalSets[muscle] ?? 0,
                       effortQualifiedSets: qualified.fractionalSets[muscle] ?? 0,
                       completedSessions: completedCount,
                       plannedSessions: block.plannedSessions, runningKilometres: block.runningKilometres,
                       recoveryNote: block.recoveryNote, reps: best.map(\.reps))
    }
}
