import Foundation

extension TrainingBlock {
    /// A run every week of the block, without a date, as an AI plan gave it (`blocks[].runSessions`). The app places
    /// one planned run per week (`runID`); the session stays with the block so a later plan can restate it.
    public struct RunSession: Hashable, Codable, Sendable {
        /// The session's key within the block.
        public var key: String
        public var purpose: PlannedRun.Purpose
        public var durationMinutes: Int?
        public var distanceMeters: Int?
        public var prescription: PlannedRun.Prescription?
        public var isOptional: Bool
        /// Calendar weekdays (1 = Sunday … 7 = Saturday) to try first, in order.
        public var preferredWeekdays: [Int]
        public var avoidsDayAfterLowerBody: Bool

        public init(
            key: String, purpose: PlannedRun.Purpose, durationMinutes: Int? = nil, distanceMeters: Int? = nil,
            prescription: PlannedRun.Prescription? = nil, isOptional: Bool = false, preferredWeekdays: [Int] = [],
            avoidsDayAfterLowerBody: Bool = false
        ) {
            self.key = key
            self.purpose = purpose
            self.durationMinutes = durationMinutes
            self.distanceMeters = distanceMeters
            self.prescription = prescription
            self.isOptional = isOptional
            self.preferredWeekdays = preferredWeekdays
            self.avoidsDayAfterLowerBody = avoidsDayAfterLowerBody
        }
    }

    /// The planned run of a block's session in a 1-based week. The same block, session and week always give the
    /// same id, so placing a plan again updates its runs instead of adding new ones.
    public static func runID(blockKey: String, session: String, week: Int) -> UUID {
        UUID.stable("ai-run|\(blockKey)/\(session)/w\(week)")
    }

    /// Ids of every run the block's sessions can place.
    public var sessionRunIDs: Set<UUID> {
        guard let planKey, let weeks = plannedWeeks, weeks > 0 else { return [] }
        return Set((1...weeks).flatMap { week in
            runSessions.map { Self.runID(blockKey: planKey, session: $0.key, week: week) }
        })
    }

    /// Ids of the runs whose session asked to stay off the day after lower-body strength.
    public var legSpacedRunIDs: Set<UUID> {
        guard let planKey, let weeks = plannedWeeks, weeks > 0 else { return [] }
        return Set((1...weeks).flatMap { week in
            runSessions.filter(\.avoidsDayAfterLowerBody).map {
                Self.runID(blockKey: planKey, session: $0.key, week: week)
            }
        })
    }
}
