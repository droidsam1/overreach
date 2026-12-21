import Domain
import Foundation

public struct StrengthCalendarDraft: Identifiable, Sendable {
    public let id: UUID
    public let isNew: Bool
    public var date: Date
    public var routineID: UUID?

    init(entry: PlannedStrength?, today: Date, calendar: Calendar) {
        id = entry?.id ?? UUID()
        isNew = entry == nil
        date = entry?.day.startDate(in: calendar) ?? today
        routineID = entry?.routineID
    }
}

public struct StrengthCalendarRow: Identifiable, Sendable {
    public let entry: PlannedStrength
    public let date: String
    public let title: String
    public var id: UUID { entry.id }
}

public struct CompletedTrainingCalendarRow: Identifiable, Sendable {
    public enum Reference: Hashable, Sendable {
        case strength(UUID)
        case run(RunActivity)
    }

    public let id: String
    public let title: String
    public let date: String
    public let isRun: Bool
    public let reference: Reference
    public var symbol: String { isRun ? "figure.run" : "dumbbell.fill" }
}

public enum HybridCalendarRow: Identifiable, Sendable {
    case run(RunningCalendarRow)
    case strength(StrengthCalendarRow)

    public enum ID: Hashable, Sendable {
        case run(UUID)
        case strength(UUID)
    }

    public var id: ID {
        switch self {
        case let .run(row): .run(row.id)
        case let .strength(row): .strength(row.id)
        }
    }

    public var day: CalendarDay {
        switch self {
        case let .run(row): row.entry.day
        case let .strength(row): row.entry.day
        }
    }

    public var title: String {
        switch self {
        case let .run(row): row.title
        case let .strength(row): row.title
        }
    }

    public var date: String {
        switch self {
        case let .run(row): row.date
        case let .strength(row): row.date
        }
    }
}

extension PlanModel {
    func assignment(
        _ draft: StrengthCalendarDraft, on day: CalendarDay, replacing previous: PlannedStrength?
    ) -> PlannedStrength {
        let fresh = PlannedStrength(id: draft.id, day: day, routineID: draft.routineID)
        guard let previous, let routine = draft.routineID, previous.routineID == routine else { return fresh }
        if previous.day == day { return previous }
        let now = clock()
        let today = CalendarDay(now, calendar: calendar)
        let completed = weekSessionsAvailable && weekSessions.contains {
            $0.routineID == routine && $0.isCompleted(through: now)
                && CalendarDay($0.startedAt, calendar: calendar) == today
        }
        if day > today {
            let reversed = previous.day == today && (completed || previous.originalDay != nil)
            return PlannedStrength(id: draft.id, day: day, routineID: routine,
                                   excludedCompletionDay: reversed ? today : previous.excludedCompletionDay)
        }
        guard day == today, day < previous.day, completed else { return fresh }
        return PlannedStrength(id: draft.id, day: day, routineID: routine,
                               originalDay: previous.originalDay ?? previous.day)
    }
}
