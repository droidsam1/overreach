import Domain
import Foundation

extension RunLiftPairingComparison {
    struct Matched {
        var differences: [Double] = []
        var effort: [Double] = []
        var unmatched = 0
    }

    private struct Pair {
        let group: Group
        let paired: Item
        let alone: Item
        let distance: TimeInterval
    }

    /// One session can be measured for several exercises; each counts once.
    private struct Use: Hashable {
        let id: String
        let outcome: Outcome

        init(_ item: Item) {
            id = item.id
            outcome = item.outcome
        }
    }

    /// Nearest date first across all groups, without replacement.
    static func match(paired: [Group: [Item]], alone: [Item]) -> (groups: [Group: Matched], unmatchedAlone: Int) {
        let possible = paired.flatMap { group, items in
            items.flatMap { item in
                alone.compactMap { other -> Pair? in
                    let distance = abs(other.startedAt.timeIntervalSince(item.startedAt))
                    guard distance <= 14 * 86_400, comparable(item, other) else { return nil }
                    return Pair(group: group, paired: item, alone: other, distance: distance)
                }
            }
        }.sorted {
            ($0.distance, $0.paired.id, $0.alone.id) < ($1.distance, $1.paired.id, $1.alone.id)
        }
        var result: [Group: Matched] = [:]
        var usedPaired: Set<Use> = []
        var usedAlone: Set<Use> = []
        for pair in possible where !usedPaired.contains(Use(pair.paired)) && !usedAlone.contains(Use(pair.alone)) {
            usedPaired.insert(Use(pair.paired))
            usedAlone.insert(Use(pair.alone))
            var matched = result[pair.group] ?? Matched()
            switch (pair.paired.measure, pair.alone.measure) {
            case let (.lift(first), .lift(second)):
                matched.differences.append(Double(first.first.reps - second.first.reps))
                if let paired = first.first.rpe, let usual = second.first.rpe { matched.effort.append(paired - usual) }
            case let (.run(_, first), .run(_, second)):
                matched.differences.append((first.speed / second.speed - 1) * 100)
            default:
                break
            }
            result[pair.group] = matched
        }
        for (group, items) in paired {
            result[group, default: Matched()].unmatched = items.filter { !usedPaired.contains(Use($0)) }.count
        }
        return (result, alone.count - usedAlone.count)
    }

    private static func comparable(_ lhs: Item, _ rhs: Item) -> Bool {
        guard lhs.outcome == rhs.outcome else { return false }
        switch (lhs.measure, rhs.measure) {
        case let (.lift(left), .lift(right)):
            guard let leftLoad = left.first.target.weightKg, let rightLoad = right.first.target.weightKg
            else { return false }
            return left.goal == right.goal && left.context == right.context && left.source == right.source
                && StrengthPerformance.sameLoad(leftLoad, rightLoad)
                && left.first.target.reps == right.first.target.reps
                && left.first.target.targetRPE == right.first.target.targetRPE
                && left.prescribed == right.prescribed
        case let (.run(leftGoal, left), .run(rightGoal, right)):
            return leftGoal == rightGoal && RunningRecoveryComparison.comparable(left, right)
        default:
            return false
        }
    }

    static func summary(_ group: Group, _ tally: Tally, isContradicted: Bool) -> GroupResult {
        let matched = tally.matched
        let differences = spread(matched.differences)
        let threshold = switch group.kind.outcome {
        case .lift: lowerReps
        case .run: lowerSpeedPercent
        }
        let pattern: Pattern = if matched.differences.count < minimumPairs {
            .insufficient
        } else if (differences.median ?? 0) <= -threshold {
            .lowerOutput
        } else {
            .similarOutput
        }
        return GroupResult(
            group: group, pairs: matched.differences.count, unmatched: matched.unmatched, differences: differences,
            effortDifferences: spread(matched.effort), symptomatic: tally.symptomatic, excluded: tally.excluded,
            shortOfPrescription: tally.shortOfPrescription, isContradicted: isContradicted, pattern: pattern
        )
    }

    private static func spread(_ values: [Double]) -> LiftingReadinessComparison.Spread {
        let range = values.min().flatMap { low in values.max().map { low...$0 } }
        return LiftingReadinessComparison.Spread(
            count: values.count, median: PerformanceComparison.median(values), range: range
        )
    }
}
