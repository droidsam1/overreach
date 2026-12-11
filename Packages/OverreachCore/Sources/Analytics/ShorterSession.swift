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
        public let reason: EvidenceReference = ShorterSession.evidence
        public var beforeSeconds: Double { before.reduce(remainingRestSeconds) { $0 + $1.seconds } }
        public var afterSeconds: Double { after.reduce(remainingRestSeconds) { $0 + $1.seconds } }
        public var removedIDs: Set<UUID> {
            Set(before.flatMap(\.rows).map(\.id)).subtracting(after.flatMap(\.rows).map(\.id))
        }
    }

    /// Defaults are product choices, not a validated minimum dose. Omission requires a separate explicit choice.
    public static func propose(
        _ work: [ExerciseWork], protected: Set<UUID>, budgetSeconds: Double,
        allowOmission: Bool = false, protectedRemainingSets: Int = 2, remainingRestSeconds: Double = 0
    ) -> Proposal {
        guard budgetSeconds.isFinite, budgetSeconds > 0 else {
            return Proposal(before: work, after: work, status: .invalidBudget)
        }
        guard work.contains(where: { protected.contains($0.id) }) else {
            return Proposal(before: work, after: work, status: .needsPriorities)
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
            while after.reduce(remainingRestSeconds, { $0 + $1.seconds }) > budgetSeconds,
                  let row = after[index].rows.lastIndex(where: { !fixed.contains($0.id) }) {
                after[index].rows.remove(at: row)
            }
        }
        let fits = after.reduce(remainingRestSeconds) { $0 + $1.seconds } <= budgetSeconds
        return Proposal(before: work, after: after, status: fits ? .withinEstimate : .exceedsBudget,
                        remainingRestSeconds: remainingRestSeconds)
    }
}
