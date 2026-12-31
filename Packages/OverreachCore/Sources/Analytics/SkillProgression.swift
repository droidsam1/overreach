import Domain
import Foundation

/// Compares logged skill sets with an athlete-declared target. Thresholds are descriptive heuristics, not
/// evidence-based measures of skill acquisition or readiness for a harder variation.
public enum SkillProgression {
    public static let evidence = EvidenceReference(key: "skill-goal-progression", level: .heuristic)

    public enum Status: String, Codable, Sendable { case unknown, progressing, holding, regressing }

    public struct Result: Hashable, Sendable {
        public let status: Status
        public let latest: Double?
        public let previous: Double?
        public let target: Double
        public let measure: SkillGoal.Measure
        public let evidence: EvidenceReference = SkillProgression.evidence
    }

    /// Optional work is evaluated only from logged sets. Skipping a session supplies no negative observation.
    public static func assess(_ goal: SkillGoal, in sessions: [StrengthSession]) -> Result {
        let exerciseIDs = goal.measure == .level ? (goal.levels ?? []) : goal.exerciseID.map { [$0] } ?? []
        let index = Dictionary(uniqueKeysWithValues: exerciseIDs.enumerated().map { ($1, $0 + 1) })
        let exposures: [(Date, Double)] = sessions.compactMap { session in
            let entries = session.entries.filter { index[$0.exerciseID] != nil && $0.countsForProgression }
            let values = entries.flatMap { entry in
                entry.sets.filter {
                    $0.hasComparableExecution && ($0.kind == .working || $0.kind == .failure)
                }.compactMap { set -> Double? in
                    switch goal.measure {
                    case .holdSeconds: return set.durationSeconds
                    case .reps: return set.reps.map(Double.init)
                    case .level:
                        guard let level = index[entry.exerciseID],
                              (set.durationSeconds ?? 0) > 0 || (set.reps ?? 0) > 0 else { return nil }
                        return Double(level)
                    }
                }
            }
            guard let best = values.max() else { return nil }
            return (session.startedAt, best)
        }.sorted { $0.0 > $1.0 }

        let latest = exposures.first?.1
        let previous = exposures.dropFirst().first?.1
        let target = Double(goal.target)
        let status: Status
        if let latest, let previous {
            if latest > previous {
                status = .progressing
            } else if latest < previous * 0.8 {
                status = .regressing
            } else {
                status = .holding
            }
        } else if let latest {
            status = latest >= target ? .progressing : .holding
        } else {
            status = .unknown
        }
        return Result(status: status, latest: latest, previous: previous, target: target, measure: goal.measure)
    }
}
