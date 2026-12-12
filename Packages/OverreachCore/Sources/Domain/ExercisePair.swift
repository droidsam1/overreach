import Foundation

/// Explicit A/B order and rests. Recovery is measured from an exercise's completed set to its next start.
public struct ExercisePair: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let first: UUID
    public let second: UUID
    public var transitionSeconds: Int
    public var roundSeconds: Int
    public var firstRecoverySeconds: Int
    public var secondRecoverySeconds: Int

    public init(
        id: UUID = UUID(), first: UUID, second: UUID, transitionSeconds: Int = 30, roundSeconds: Int,
        firstRecoverySeconds: Int, secondRecoverySeconds: Int
    ) {
        self.id = id
        self.first = first
        self.second = second
        self.transitionSeconds = transitionSeconds
        self.roundSeconds = roundSeconds
        self.firstRecoverySeconds = firstRecoverySeconds
        self.secondRecoverySeconds = secondRecoverySeconds
    }

    public func contains(_ exerciseID: UUID) -> Bool { first == exerciseID || second == exerciseID }

    public func recovery(for exerciseID: UUID) -> Int {
        exerciseID == first ? firstRecoverySeconds : secondRecoverySeconds
    }

    public var isValid: Bool {
        first != second
            && [transitionSeconds, roundSeconds, firstRecoverySeconds, secondRecoverySeconds]
                .allSatisfy { (0...3_600).contains($0) }
    }

    public static func valid(_ pairs: [Self], in order: [UUID]) -> Bool {
        var members: Set<UUID> = []
        var ids: Set<UUID> = []
        return pairs.allSatisfy { pair in
            guard pair.isValid, ids.insert(pair.id).inserted,
                let index = order.firstIndex(of: pair.first), index + 1 < order.count,
                order[index + 1] == pair.second
            else { return false }
            return members.insert(pair.first).inserted && members.insert(pair.second).inserted
        }
    }
}
