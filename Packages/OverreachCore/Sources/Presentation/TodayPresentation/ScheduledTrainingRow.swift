import Domain
import Foundation
import PresentationKit

public struct ScheduledTrainingRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let status: String?
    public let occurrence: TodayPlannedOccurrence

    static func strength(
        _ assignment: PlannedStrength, routine: Routine?, sessions: [StrengthSession], now: Date, calendar: Calendar
    ) -> Self {
        guard let routineID = assignment.routineID else {
            let title = assignment.displayName(routineName: nil)
            return Self(
                id: assignment.id, title: title, status: nil,
                occurrence: TodayPlannedOccurrence(
                    id: assignment.id, title: title,
                    date: assignment.day.startDate(in: calendar).formatted(
                        Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).day()
                            .month(.abbreviated)
                    ), reference: .strength(assignment)
                )
            )
        }
        let completed = sessions.first { session in
            session.routineID == routineID && CalendarDay(session.startedAt, calendar: calendar) == assignment.day
                && session.isCompleted(through: now)
        }
        let name = routine?.name ?? completed?.name
        return Self(
            id: assignment.id,
            title: assignment.displayName(routineName: name),
            status: completed == nil ? nil : L10n.text("Completed"),
            occurrence: TodayPlannedOccurrence(
                id: assignment.id, title: assignment.displayName(routineName: name),
                date: assignment.day.startDate(in: calendar).formatted(
                    Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).day()
                        .month(.abbreviated)
                ), status: completed == nil ? nil : L10n.text("Completed"), reference: .strength(assignment)
            )
        )
    }

    static func run(_ entry: PlannedRun, format: Format, calendar: Calendar) -> Self {
        Self(
            id: entry.id,
            title: entry.calendarTitle(format: format),
            status: entry.completion == nil ? nil : L10n.text("Completed"),
            occurrence: TodayPlannedOccurrence(
                id: entry.id, title: entry.calendarTitle(format: format),
                date: entry.day.startDate(in: calendar).formatted(
                    Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).day()
                        .month(.abbreviated)
                ), status: entry.completion == nil ? nil : L10n.text("Completed"), reference: .run(entry)
            )
        )
    }
}

public struct TodayPlannedOccurrence: Identifiable, Hashable, Sendable {
    public enum Reference: Hashable, Sendable {
        case strength(PlannedStrength)
        case run(PlannedRun)
    }

    public let id: UUID
    public let title: String
    public let date: String
    public let status: String?
    public let detail: String?
    public let reference: Reference

    public init(
        id: UUID, title: String, date: String, status: String? = nil, detail: String? = nil,
        reference: Reference
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.status = status
        self.detail = detail
        self.reference = reference
    }
}
