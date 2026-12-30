import Domain
import Foundation

/// Conservative between-set coaching defaults, not an estimate of readiness or strength.
public enum IntraSessionAdjustment {
    /// Bump the revision in any change that alters which suggestion an athlete gets, here or in the eligibility,
    /// inputs and triggers of `WorkoutPresentation` (ADR-0073, "Policy identity").
    public static let policy = PolicyRevision(family: "strength.next-set-adjustment", revision: 2)

    public struct Observation: Hashable, Sendable {
        public var target: PlannedSet
        public var weightKg: Double?
        public var reps: Int?
        public var rpe: Double?

        public init(target: PlannedSet, weightKg: Double?, reps: Int?, rpe: Double?) {
            self.target = target
            self.weightKg = weightKg
            self.reps = reps
            self.rpe = rpe
        }
    }

    public enum Reason: Hashable, Sendable {
        case immediateReduction
        case repeatedHighEffort
        case repeatedLowEffort
        case restBeforeNextSet
        case editNextSet
    }

    public struct Proposal: Hashable, Sendable {
        public let target: PlannedSet
        public let reason: Reason
        public var policy: PolicyRevision { IntraSessionAdjustment.policy }
        public var evidence: [EvidenceReference] {
            [
                EvidenceReference(key: "intra-session-adjustment", level: .heuristic),
                EvidenceReference(key: "intra-session-rpe", level: .moderate),
                EvidenceReference(key: "intra-session-fatigue", level: .moderate)
            ]
        }
    }

    /// `recent` keeps chronological neighbors, including missing ratings; callers must not compact it.
    /// Callers establish explicit effort provenance, straight-set eligibility and completion order.
    /// A positive increment describes a known regular equipment grid starting at zero kilograms. With `repsOnly`
    /// (no load, band or assistance) the weight may be missing, never changes, and nothing is increased.
    public static func suggest(
        next: PlannedSet, recent: [Observation], incrementKg: Double,
        repRange: ClosedRange<Int>?, allowsIncrease: Bool, repsOnly: Bool = false
    ) -> Proposal? {
        let incrementKg = repsOnly ? 0 : incrementKg
        let allowsIncrease = allowsIncrease && !repsOnly
        guard valid(next, repsOnly), let latest = recent.last,
              matches(latest, next, repsOnly), let reps = latest.reps,
              (0...next.reps).contains(reps) else { return nil }
        let effort = latest.rpe.flatMap { $0.isFinite && (0...10).contains($0) ? $0 : nil }
        let immediate = reps < latest.target.reps
            || effort.map { $0 == 10 || $0 >= next.targetRPE + 2 } == true
        if immediate {
            return adjustment(next, incrementKg, repRange, .immediateReduction)
        }
        guard let effort else { return nil }
        let previous = recent.dropLast().last
        let pairEffort: Double? = previous.flatMap { observation in
            guard matches(observation, next, repsOnly), observation.reps == next.reps,
                  let rpe = observation.rpe, rpe.isFinite, (0...10).contains(rpe) else { return nil }
            return rpe
        }
        if effort > next.targetRPE + 1 {
            if let pairEffort, pairEffort > next.targetRPE + 1 {
                return adjustment(next, incrementKg, repRange, .repeatedHighEffort)
            }
            return Proposal(target: next, reason: .restBeforeNextSet)
        }
        if allowsIncrease, let pairEffort, pairEffort <= next.targetRPE - 1,
           effort <= next.targetRPE - 1, effort <= pairEffort {
            return adjustment(next, incrementKg, repRange, .repeatedLowEffort)
        }
        return nil
    }

    private static func valid(_ target: PlannedSet, _ repsOnly: Bool) -> Bool {
        guard let load = target.weightKg ?? (repsOnly ? 0 : nil) else { return false }
        return load.isFinite && (repsOnly ? load >= 0 : load > 0) && target.reps > 0
            && (6...9).contains(target.targetRPE)
    }

    private static func matches(_ observation: Observation, _ next: PlannedSet, _ repsOnly: Bool) -> Bool {
        guard valid(observation.target, repsOnly),
              let actual = observation.weightKg ?? (repsOnly ? 0 : nil), actual.isFinite,
              repsOnly ? actual >= 0 : actual > 0 else { return false }
        let prescribed = observation.target.weightKg ?? 0
        let nextLoad = next.weightKg ?? 0
        return StrengthPerformance.sameLoad(actual, prescribed)
            && StrengthPerformance.sameLoad(prescribed, nextLoad)
            && observation.target.reps == next.reps && observation.target.targetRPE == next.targetRPE
    }

    private static func adjustment(
        _ next: PlannedSet, _ step: Double,
        _ range: ClosedRange<Int>?, _ reason: Reason
    ) -> Proposal {
        var target = next
        let increase = reason == .repeatedLowEffort
        if let load = next.weightKg, step.isFinite, step > 0 {
            // Work in grid indices, with a tiny tolerance only for floating-point boundary noise.
            let epsilon = 0.000000001
            let lower = increase ? floor(load / step + epsilon) + 1 : ceil(load * 0.9 / step - epsilon)
            let upper = increase ? floor(load * 1.05 / step + epsilon)
                : ceil(load / step - epsilon) - 1
            if lower.isFinite, upper.isFinite, lower <= upper, upper > 0 {
                let desired = load * (reason == .immediateReduction ? 0.9 : 0.95) / step
                // Nearest available reduction; half steps choose the lighter weight.
                let index = increase ? lower : min(upper, max(max(1, lower), ceil(desired - 0.5 - epsilon)))
                let weight = index * step
                if weight.isFinite, weight > 0, increase ? weight > load : weight < load {
                    target.weightKg = weight
                    return Proposal(target: target, reason: reason)
                }
            }
        }
        if let range, range.lowerBound > 0, range.contains(next.reps) {
            let reps = increase ? (next.reps < range.upperBound ? next.reps + 1 : next.reps)
                : max(range.lowerBound, next.reps - (reason == .immediateReduction ? 2 : 1))
            if reps != next.reps {
                target.reps = reps
                return Proposal(target: target, reason: reason)
            }
        }
        return Proposal(target: next, reason: .editNextSet)
    }
}
