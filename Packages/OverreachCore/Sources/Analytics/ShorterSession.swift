import Domain
import Foundation

/// Optional current-session heuristic. It removes rows; it never changes load, effort, rest or completed data.
public enum ShorterSession {
    public static let evidence = EvidenceReference(key: "time-limited-strength-session", level: .heuristic)

    public struct Row: Hashable, Sendable {
        public let id: UUID
        public let durationSeconds: Double?
        public let isFixed: Bool
        public let isWarmUp: Bool
        public let isCompleted: Bool

        public init(id: UUID, durationSeconds: Double? = nil, isFixed: Bool = false, isWarmUp: Bool = false,
                    isCompleted: Bool = false) {
            self.id = id
            self.durationSeconds = durationSeconds
            self.isFixed = isFixed
            self.isWarmUp = isWarmUp
            self.isCompleted = isCompleted
        }
    }

    public struct ExerciseWork: Hashable, Sendable {
        public let id: UUID
        public var rows: [Row]
        public let restSeconds: Int
        public let unilateral: Bool

        public init(id: UUID, rows: [Row], restSeconds: Int, unilateral: Bool = false) {
            self.id = id
            self.rows = rows
            self.restSeconds = restSeconds
            self.unilateral = unilateral
        }

        public var seconds: Double {
            SessionDurationEstimate.seconds(setDurations: rows.filter { !$0.isCompleted }.map(\.durationSeconds),
                                            restSeconds: restSeconds, unilateral: unilateral)
        }
    }

    public enum Status: Hashable, Sendable { case needsPriorities, withinEstimate, exceedsBudget, invalidBudget }

    public struct Proposal: Hashable, Sendable {
        public let before: [ExerciseWork]
        public let after: [ExerciseWork]
        public let status: Status
        public var remainingRestSeconds = 0.0
        public var pairs: [ExercisePair] = []
        public let reason: EvidenceReference = ShorterSession.evidence
        public var beforeSeconds: Double { remainingRestSeconds + ShorterSession.seconds(before, pairs: pairs) }
        public var afterSeconds: Double { remainingRestSeconds + ShorterSession.seconds(after, pairs: pairs) }
        public var removedIDs: Set<UUID> {
            Set(before.flatMap(\.rows).map(\.id)).subtracting(after.flatMap(\.rows).map(\.id))
        }
    }

    /// Defaults are product choices, not a validated minimum dose. Omission requires a separate explicit choice.
    public static func propose(
        _ work: [ExerciseWork], protected: Set<UUID>, budgetSeconds: Double,
        allowOmission: Bool = false, protectedRemainingSets: Int = 2, remainingRestSeconds: Double = 0,
        pairs: [ExercisePair] = []
    ) -> Proposal {
        guard budgetSeconds.isFinite, budgetSeconds > 0 else {
            return Proposal(before: work, after: work, status: .invalidBudget, pairs: pairs)
        }
        guard work.contains(where: { protected.contains($0.id) }) else {
            return Proposal(before: work, after: work, status: .needsPriorities, pairs: pairs)
        }
        let remainingRestSeconds = remainingRestSeconds.isFinite ? max(0, remainingRestSeconds) : 0
        var after = work
        var fixed = Set(work.flatMap(\.rows).filter { $0.isFixed || $0.isWarmUp || $0.isCompleted }.map(\.id))
        for exercise in work {
            let remaining = exercise.rows.filter { !$0.isFixed && !$0.isWarmUp && !$0.isCompleted }
            let floor = protected.contains(exercise.id) ? max(0, protectedRemainingSets) : (allowOmission ? 0 : 1)
            fixed.formUnion(remaining.prefix(floor).map(\.id))
        }
        // Latest non-priority work first, then excess priority sets above the protected floor.
        let order = work.indices.reversed().filter { !protected.contains(work[$0].id) }
            + work.indices.reversed().filter { protected.contains(work[$0].id) }
        for index in order {
            while remainingRestSeconds + seconds(after, pairs: pairs) > budgetSeconds,
                  let row = after[index].rows.lastIndex(where: { !fixed.contains($0.id) }) {
                after[index].rows.remove(at: row)
            }
        }
        let fits = remainingRestSeconds + seconds(after, pairs: pairs) <= budgetSeconds
        return Proposal(before: work, after: after, status: fits ? .withinEstimate : .exceedsBudget,
                        remainingRestSeconds: remainingRestSeconds, pairs: pairs)
    }

    private static func seconds(_ work: [ExerciseWork], pairs: [ExercisePair]) -> Double {
        var total = work.reduce(0) { $0 + $1.seconds }
        for pair in pairs {
            guard let first = work.first(where: { $0.id == pair.first }),
                  let second = work.first(where: { $0.id == pair.second }) else { continue }
            let firstSets = first.rows.filter { !$0.isWarmUp }.map {
                PairedSets.TimedSet(duration: $0.durationSeconds, isPending: !$0.isCompleted)
            }
            let secondSets = second.rows.filter { !$0.isWarmUp }.map {
                PairedSets.TimedSet(duration: $0.durationSeconds, isPending: !$0.isCompleted)
            }
            total += PairedSets.remainingSeconds(pair, first: firstSets, second: secondSets)
                + warmUpSeconds(first) + warmUpSeconds(second) - first.seconds - second.seconds
        }
        return total
    }

    private static func warmUpSeconds(_ work: ExerciseWork) -> Double {
        let warmUps = work.rows.filter { $0.isWarmUp && !$0.isCompleted }
        guard !warmUps.isEmpty else { return 0 }
        let pause = work.rows.contains { !$0.isWarmUp && !$0.isCompleted } ? work.restSeconds : 0
        return SessionDurationEstimate.seconds(setDurations: warmUps.map(\.durationSeconds),
                                               restSeconds: work.restSeconds, unilateral: work.unilateral)
            + Double(pause)
    }
}
