import Domain
import Foundation

/// Describes recorded work, never scores whether a deload worked (`deload-follow-through`).
public enum DeloadFollowThrough {
    public static let evidence = EvidenceReference(key: "deload-follow-through", level: .heuristic)

    public struct Settings: Sendable {
        /// Product expiry, not a physiological recovery deadline.
        public var recentDays = 14
        public init() {}
    }

    public struct Dose: Hashable, Sendable {
        public let sessions: Int
        public let workingSets: Int
        public let setsWithEffort: Int
        public let averageRPE: Double?
    }

    public static func eligible(
        _ record: DeloadRecord, today: CalendarDay, settings: Settings = .init(), calendar: Calendar = .current
    ) -> Bool {
        guard record.days > 0, let followUp = record.followUp, followUp.answer == nil,
              followUp.acceptedOn == record.start else { return false }
        let end = record.start.adding(days: record.days, calendar: calendar)
        return today >= end && today < end.adding(days: settings.recentDays, calendar: calendar)
    }

    /// Call with completed, canonical logged sessions. Watch recordings never supply sets or RPE.
    public static func dose(sessions: [StrengthSession], range: Range<CalendarDay>, calendar: Calendar) -> Dose {
        var sessionIDs = Set<UUID>()
        var setIDs = Set<UUID>()
        let logged = sessions.filter {
            range.contains(CalendarDay($0.startedAt, calendar: calendar)) && sessionIDs.insert($0.id).inserted
        }
        let sets = logged.flatMap(\.entries).flatMap(\.sets).filter {
            $0.isWorking && setIDs.insert($0.id).inserted
        }
        let effort = sets.compactMap(\.rpe).filter { $0.isFinite && (1...10).contains($0) }
        return Dose(
            sessions: logged.count, workingSets: sets.count, setsWithEffort: effort.count,
            averageRPE: effort.isEmpty ? nil : effort.reduce(0, +) / Double(effort.count)
        )
    }
}
