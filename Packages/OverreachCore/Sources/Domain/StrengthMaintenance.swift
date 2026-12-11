import Foundation

/// The athlete's reason for keeping a reduced strength dose for a limited time.
public enum StrengthMaintenancePriority: String, Hashable, Codable, Sendable, CaseIterable {
    case running, busySchedule, strengthRetention
}

/// Working-set counts for one exercise in one routine. The original count records what the athlete reviewed.
public struct StrengthMaintenanceDose: Hashable, Codable, Sendable {
    public let routineID: UUID
    public let exerciseID: UUID
    public let originalSets: Int
    public var sets: Int

    public init(routineID: UUID, exerciseID: UUID, originalSets: Int, sets: Int) {
        self.routineID = routineID
        self.exerciseID = exerciseID
        self.originalSets = originalSets
        self.sets = sets
    }
}

/// A dated overlay on normal strength work. The original routines and progressions stay available after expiry.
public struct StrengthMaintenanceIntent: Hashable, Codable, Sendable {
    public var start: CalendarDay
    public var end: CalendarDay
    public var review: CalendarDay
    public var priority: StrengthMaintenancePriority
    public var exerciseIDs: Set<UUID>
    public var muscleGroups: Set<MuscleGroup>
    public var doses: [StrengthMaintenanceDose]

    public init(
        start: CalendarDay, end: CalendarDay, review: CalendarDay, priority: StrengthMaintenancePriority,
        exerciseIDs: Set<UUID>, muscleGroups: Set<MuscleGroup>, doses: [StrengthMaintenanceDose]
    ) {
        self.start = start
        self.end = end
        self.review = review
        self.priority = priority
        self.exerciseIDs = exerciseIDs
        self.muscleGroups = muscleGroups
        self.doses = doses
    }

    public var isValid: Bool {
        guard start <= review, review <= end, !doses.isEmpty,
              Set(doses.map(\.exerciseID)) == exerciseIDs else { return false }
        let byRoutine = Dictionary(grouping: doses, by: \.routineID)
        return byRoutine.values.allSatisfy { entries in
            Set(entries.map(\.exerciseID)).count == entries.count
                && entries.allSatisfy { $0.sets > 0 && $0.sets <= $0.originalSets }
        }
    }

    /// The start and end are both included. Review is a reminder, so the end still controls expiry.
    public func contains(_ day: CalendarDay) -> Bool {
        day >= start && day <= end && isValid
    }
}
