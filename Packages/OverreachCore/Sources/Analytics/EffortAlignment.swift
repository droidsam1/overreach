import Domain
import Foundation

/// Identifies recurring differences between a recorded strength prescription and reported set effort.
public enum EffortAlignment {
    public enum Direction: Hashable, Sendable {
        case easier, harder
    }

    public struct SetCounts: Hashable, Sendable {
        public let planned: Int
        public let completed: Int
        public let comparable: Int
        public let offTarget: Int
    }

    public struct Finding: Hashable, Sendable {
        public let exerciseID: UUID
        public let previousSessionID: UUID
        public let previousDate: Date
        public let direction: Direction
        public let currentSets: SetCounts
        public let previousSets: SetCounts

        public var matchedSets: Int { currentSets.comparable + previousSets.comparable }
        public var offTargetSets: Int { currentSets.offTarget + previousSets.offTarget }
        public let typicalRPE: Double
        public let targetRPE: Double

        public var evidence: [EvidenceReference] {
            [
                EvidenceReference(key: "repeated-effort-mismatch", level: .heuristic),
                EvidenceReference(key: "rir-estimation", level: .moderate)
            ]
        }
    }

    public static func findings(
        for session: StrengthSession, history: [StrengthSession], calendar: Calendar = .current
    ) -> [Finding] {
        guard session.source == .app, session.rotationCap?.maximumRPE == nil else { return [] }
        let sessionDay = CalendarDay(session.startedAt, calendar: calendar)
        let windowStart = calendar.date(byAdding: .day, value: -42, to: session.startedAt) ?? session.startedAt
        let prior = history.filter {
            $0.id != session.id && $0.startedAt < session.startedAt && $0.startedAt >= windowStart
                && sameRoutine($0, session)
        }.sorted { $0.startedAt > $1.startedAt }
        return session.entries.compactMap { entry in
            guard session.entries.filter({ $0.exerciseID == entry.exerciseID }).count == 1,
                  let previous = prior.first(where: { $0.entries.contains { $0.exerciseID == entry.exerciseID } }),
                  CalendarDay(previous.startedAt, calendar: calendar) < sessionDay,
                  previous.source == .app, previous.rotationCap?.maximumRPE == nil,
                  let earlier = previous.entries.first(where: { $0.exerciseID == entry.exerciseID }),
                  previous.entries.filter({ $0.exerciseID == entry.exerciseID }).count == 1,
                  let today = observation(entry), let before = observation(earlier),
                  today.isComparable(with: before), today.direction == before.direction else { return nil }
            let ratings = (today.ratings + before.ratings).sorted()
            let middle = ratings.count / 2
            let median = ratings.count.isMultiple(of: 2) ? (ratings[middle - 1] + ratings[middle]) / 2 : ratings[middle]
            return Finding(
                exerciseID: entry.exerciseID, previousSessionID: previous.id, previousDate: previous.startedAt,
                direction: today.direction, currentSets: today.counts(for: entry),
                previousSets: before.counts(for: earlier),
                typicalRPE: median, targetRPE: today.prescription[0].targetRPE
            )
        }
    }

    public struct RoutinePattern: Hashable, Sendable {
        public let findings: [Finding]

        public let direction: Direction
        public let previousDate: Date
    }

    /// The same lifts need to miss in the same direction in both of the same two workouts.
    public static func routinePatterns(in findings: [Finding]) -> [RoutinePattern] {
        let bySession = Dictionary(grouping: findings, by: \.previousSessionID)
        return [Direction.harder, .easier].flatMap { direction in
            var seen: Set<UUID> = []
            return findings.compactMap { finding -> RoutinePattern? in
                guard finding.direction == direction, seen.insert(finding.previousSessionID).inserted,
                      let group = bySession[finding.previousSessionID]?.filter({ $0.direction == direction }),
                      Set(group.map(\.exerciseID)).count >= 2 else { return nil }
                return RoutinePattern(findings: group, direction: direction, previousDate: finding.previousDate)
            }
        }
    }

    private struct Observation {
        let prescription: [RecordedExerciseTarget.Set]
        let direction: Direction
        let ratings: [Double]
        let offTarget: Int
        let isReducedDay: Bool

        /// A reduced day can ask for fewer sets and less effort, so only its load and reps have to match.
        func isComparable(with other: Observation) -> Bool {
            guard isReducedDay || other.isReducedDay else { return prescription == other.prescription }
            return prescription.first?.weightKg == other.prescription.first?.weightKg
                && prescription.first?.reps == other.prescription.first?.reps
        }

        func counts(for entry: ExerciseEntry) -> SetCounts {
            SetCounts(
                planned: prescription.count, completed: entry.sets.count(where: \.isWorking),
                comparable: ratings.count, offTarget: offTarget
            )
        }
    }

    private static func observation(_ entry: ExerciseEntry) -> Observation? {
        let reduced = entry.isCompletedReducedDay
        guard reduced || entry.countsForProgression && entry.recordedStrengthTarget?.isReducedDay == false,
              let target = entry.recordedStrengthTarget,
              !target.differentEquipment, target.unavailableSetIndices.isEmpty,
              let performed = target.performedSetIDs, performed.count == target.sets.count else { return nil }
        let starting = target.startingSets ?? target.sets
        guard starting.count == target.sets.count, let first = starting.first,
              (6...9).contains(first.targetRPE), first.reps > 0,
              (first.weightKg ?? 0).isFinite, (first.weightKg ?? 0) >= 0,
              starting.allSatisfy({ $0 == first }) else { return nil }
        let load = first.weightKg ?? 0
        let ratings = target.sets.enumerated().compactMap { index, effective -> Double? in
            // A set intentionally changed in the workout no longer samples the starting prescription.
            guard effective == first, let id = performed[index],
                  let actual = entry.sets.first(where: { $0.id == id && $0.kind == .working }),
                  StrengthPerformance.sameLoad(actual.weightKg ?? 0, load),
                  actual.reps == first.reps, let rpe = actual.rpe, (1...10).contains(rpe) else { return nil }
            return rpe
        }
        guard !ratings.isEmpty else { return nil }
        let hard = ratings.count(where: { $0 > first.targetRPE + 1 })
        let easy = ratings.count(where: { $0 <= first.targetRPE - 1 })
        let acceptedReduction = target.startingSets != nil && target.sets.contains {
            let weight = $0.weightKg ?? load
            return (weight < load && $0.reps == first.reps) || (weight == load && $0.reps < first.reps)
        }
        if acceptedReduction, easy == 0, ratings.contains(where: { $0 == 10 || $0 >= first.targetRPE + 2 }) {
            return Observation(prescription: starting, direction: .harder, ratings: ratings, offTarget: hard,
                               isReducedDay: reduced)
        }
        guard ratings.count >= 2, ratings.count > starting.count / 2 else { return nil }
        if hard >= 2, hard > ratings.count / 2, easy == 0 {
            return Observation(prescription: starting, direction: .harder, ratings: ratings, offTarget: hard,
                               isReducedDay: reduced)
        }
        // Easy work on a reduced day is what the day asked for.
        if !reduced, easy >= 2, easy > ratings.count / 2, hard == 0 {
            return Observation(prescription: starting, direction: .easier, ratings: ratings, offTarget: easy,
                               isReducedDay: false)
        }
        return nil
    }

    private static func sameRoutine(_ first: StrengthSession, _ second: StrengthSession) -> Bool {
        guard first.focus == second.focus else { return false }
        if let routine = second.routineID { return first.routineID == routine }
        return first.routineID == nil && first.name == second.name
    }
}
