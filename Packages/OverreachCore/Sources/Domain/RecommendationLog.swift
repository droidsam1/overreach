import Foundation

/// What a saved workout remembers about the suggestions shown in it (ADR-0073). No log means the workout was not
/// recorded; an empty one that it was recorded and had no exposure. It never enters reports or AI exchange.
public struct RecommendationLog: Hashable, Codable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    /// The automatic preference the workout started with.
    public var automaticAtStart: Bool
    public var records: [RecommendationRecord]

    public init(
        version: Int = RecommendationLog.currentVersion, automaticAtStart: Bool,
        records: [RecommendationRecord] = []
    ) {
        self.version = version
        self.automaticAtStart = automaticAtStart
        self.records = records
    }

    /// Forgets the exposures of exercises removed from a saved workout.
    public mutating func removeRecords(entryIDs: Set<UUID>) {
        records.removeAll { entryIDs.contains($0.entryID) }
    }
}

/// One exposure: a suggestion shown, or applied automatically, and what became of it.
public struct RecommendationRecord: Identifiable, Hashable, Codable, Sendable {
    public static let nextSetKind = "nextSetAdjustment"

    /// The outcome for one set. `mode` and `action` are strings so that values from a newer app are reported as
    /// unknown instead of failing the backup.
    public struct SetOutcome: Hashable, Codable, Sendable {
        public static let manual = "manual"
        public static let automatic = "automatic"
        public static let applied = "applied"
        public static let changed = "changed"
        public static let dismissed = "dismissed"
        public static let ignored = "ignored"
        public static let withdrawn = "withdrawn"

        public var setID: UUID
        public var mode: String
        public var wasApplied: Bool
        public var action: String

        public init(setID: UUID, mode: String, wasApplied: Bool, action: String) {
            self.setID = setID
            self.mode = mode
            self.wasApplied = wasApplied
            self.action = action
        }
    }

    public let id: UUID
    public var kind: String
    public var shownAt: Date
    /// Absent = unknown; never filled from the installed build.
    public var policy: PolicyRevision?
    public var entryID: UUID
    public var sourceSetID: UUID
    public var base: RecordedExerciseTarget.Set
    public var proposed: RecordedExerciseTarget.Set?
    /// The suggested set first, then matching sets.
    public var sets: [SetOutcome]

    public init(
        id: UUID = UUID(), kind: String = RecommendationRecord.nextSetKind, shownAt: Date, policy: PolicyRevision?,
        entryID: UUID, sourceSetID: UUID, base: RecordedExerciseTarget.Set, proposed: RecordedExerciseTarget.Set?,
        sets: [SetOutcome]
    ) {
        self.id = id
        self.kind = kind
        self.shownAt = shownAt
        self.policy = policy
        self.entryID = entryID
        self.sourceSetID = sourceSetID
        self.base = base
        self.proposed = proposed
        self.sets = sets
    }
}

extension Array where Element == StrengthSession {
    /// A restore replaces a session with the backup's copy, but removes nothing (ADR-0018): a copy without a log
    /// keeps the device's.
    public func keepingRecommendationLogs(from device: [StrengthSession]) -> [StrengthSession] {
        let logs = Dictionary(
            device.compactMap { session in session.recommendationLog.map { (session.id, $0) } },
            uniquingKeysWith: { first, _ in first }
        )
        return map { session in
            var session = session
            session.recommendationLog = session.recommendationLog ?? logs[session.id]
            return session
        }
    }
}
