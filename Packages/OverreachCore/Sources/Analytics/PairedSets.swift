import Domain
import Foundation

/// Pairing suitability and timing are conservative product heuristics, never adaptation guarantees.
public enum PairedSets {
    public static let evidence = [
        EvidenceReference(key: "paired-set-efficiency", level: .moderate),
        EvidenceReference(key: "paired-set-policy", level: .heuristic),
    ]

    public static func eligible(_ first: Exercise, _ second: Exercise, priorities: Set<UUID> = []) -> Bool {
        let accessories: Set<ExerciseProgressionProfile> = [.isolation, .highRepAccessory, .bodyweightAccessory]
        guard first.id != second.id, !priorities.contains(first.id), !priorities.contains(second.id),
            let firstProfile = first.effectiveProgressionProfile, accessories.contains(firstProfile),
            let secondProfile = second.effectiveProgressionProfile, accessories.contains(secondProfile)
        else { return false }
        let left = first.primaryMuscles.union(first.secondaryMuscles)
        let right = second.primaryMuscles.union(second.secondaryMuscles)
        guard !first.primaryMuscles.isEmpty, !second.primaryMuscles.isEmpty,
            first.primaryMuscles.isDisjoint(with: first.secondaryMuscles),
            second.primaryMuscles.isDisjoint(with: second.secondaryMuscles),
            !left.contains(where: \.isLegacyAggregate), !right.contains(where: \.isLegacyAggregate)
        else { return false }
        return Set(left.map(\.broadGroup)).isDisjoint(with: Set(right.map(\.broadGroup)))
    }

    public struct Step: Equatable, Sendable {
        public let exerciseID: UUID
        public let setIndex: Int
        public let round: Int

        public init(exerciseID: UUID, setIndex: Int, round: Int) {
            self.exerciseID = exerciseID
            self.setIndex = setIndex
            self.round = round
        }
    }

    public static func order(_ pair: ExercisePair, firstCount: Int, secondCount: Int) -> [Step] {
        (0..<max(0, firstCount, secondCount)).flatMap { index in
            var steps: [Step] = []
            if index < firstCount { steps.append(Step(exerciseID: pair.first, setIndex: index, round: index + 1)) }
            if index < secondCount { steps.append(Step(exerciseID: pair.second, setIndex: index, round: index + 1)) }
            return steps
        }
    }

    /// Minimum pause after `previous` before `next`, including actual time spent on the other exercise.
    public static func pause(
        _ pair: ExercisePair, previous: UUID, next: UUID, elapsedSinceNext: Double?, elapsedSincePrevious: Double = 0
    ) -> Int {
        let recovery = pair.recovery(for: next)
        let phase =
            previous == next
            ? recovery
            : (previous == pair.first && next == pair.second ? pair.transitionSeconds : pair.roundSeconds)
        let remaining = elapsedSinceNext.map { max(0, Double(recovery) - $0) } ?? 0
        return Int(max(0, Double(phase) - elapsedSincePrevious, remaining).rounded(.up))
    }

    public struct Duration: Equatable, Sendable {
        public let paired: ClosedRange<Int>
        public let serial: ClosedRange<Int>
        /// Includes zero because setup, queues and individual recovery can erase any simulated saving.
        public var possibleSaving: ClosedRange<Int> {
            0...max(0, serial.lowerBound - paired.lowerBound, serial.upperBound - paired.upperBound)
        }
    }

    public struct TimedSet: Sendable {
        public let duration: Double?
        public let isPending: Bool

        public init(duration: Double? = nil, isPending: Bool = true) {
            self.duration = duration
            self.isPending = isPending
        }
    }

    /// Retains original round positions when estimating only the remaining rows of a live workout.
    public static func remainingSeconds(_ pair: ExercisePair, first: [TimedSet], second: [TimedSet]) -> Double {
        let steps = order(pair, firstCount: first.count, secondCount: second.count).filter { step in
            (step.exerciseID == pair.first ? first : second)[step.setIndex].isPending
        }
        var end = 0.0
        var last: [UUID: Double] = [:]
        for (index, step) in steps.enumerated() {
            if index > 0 {
                end += Double(pause(pair, previous: steps[index - 1].exerciseID, next: step.exerciseID,
                                    elapsedSinceNext: last[step.exerciseID].map { end - $0 }))
            }
            let duration = (step.exerciseID == pair.first ? first : second)[step.setIndex].duration
            end += duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 30
            last[step.exerciseID] = end
        }
        return end
    }

    public static func duration(
        _ pair: ExercisePair, firstCount: Int, secondCount: Int, setSeconds: ClosedRange<Int> = 20...45
    ) -> Duration {
        let steps = order(pair, firstCount: firstCount, secondCount: secondCount)
        func estimate(setSeconds: Int) -> Int {
            var end = 0
            var last: [UUID: Int] = [:]
            for (index, step) in steps.enumerated() {
                if index > 0 {
                    let elapsed = last[step.exerciseID].map { Double(end - $0) }
                    end += pause(
                        pair, previous: steps[index - 1].exerciseID, next: step.exerciseID,
                        elapsedSinceNext: elapsed)
                }
                end += setSeconds
                last[step.exerciseID] = end
            }
            return end
        }
        let count = max(0, firstCount) + max(0, secondCount)
        let rest =
            max(0, firstCount - 1) * pair.firstRecoverySeconds
            + max(0, secondCount - 1) * pair.secondRecoverySeconds
        return Duration(
            paired: estimate(setSeconds: setSeconds.lowerBound)...estimate(setSeconds: setSeconds.upperBound),
            serial: (count * setSeconds.lowerBound + rest)...(count * setSeconds.upperBound + rest))
    }
}
