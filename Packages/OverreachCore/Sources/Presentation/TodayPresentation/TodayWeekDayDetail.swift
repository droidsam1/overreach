import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayWeek {
    static func dayDetail(
        _ progressDay: WeekProgress.Day, occurrences: [TodayPlannedOccurrence],
        completed: [TodayCompletedSession], cardio: [CardioActivitySummary], calendar: Calendar
    ) -> WeekDayDetail {
        let day = progressDay.day
        let reference = progressDay.referenceDay
        var rows: [WeekDayDetail.Activity] = []
        for occurrence in occurrences {
            let date: CalendarDay
            let optional: Bool
            switch occurrence.reference {
            case let .strength(entry): date = entry.day; optional = progressDay.plannedOptionalStrength
            case let .run(entry): date = entry.day; optional = entry.isOptional
            }
            guard date == day else { continue }
            let state: WeekDayDetail.State = occurrence.status != nil ? .done
                : optional ? .optional : day < reference ? .missed : .planned
            rows.append(.init(title: occurrence.title, state: state))
        }
        // Each scheduled occurrence can account for one completed recording.
        var matchedOccurrences = Set<Int>()
        for session in completed where session.day == day {
            let match = occurrences.enumerated().first { index, occurrence in
                !matchedOccurrences.contains(index) && matches(occurrence, session: session, day: day)
            }
            if let match {
                matchedOccurrences.insert(match.offset)
            } else {
                rows.append(.init(title: session.title, state: .done))
            }
        }
        for activity in cardio where CalendarDay(activity.startedAt, calendar: calendar) == day {
            rows.append(.init(title: activity.title, state: .done))
        }
        return WeekDayDetail(day: day, activities: rows, calendar: calendar)
    }

    private static func matches(
        _ occurrence: TodayPlannedOccurrence, session: TodayCompletedSession, day: CalendarDay
    ) -> Bool {
        guard occurrence.status != nil else { return false }
        switch (occurrence.reference, session.reference) {
        case let (.strength(entry), .strength):
            return entry.day == day && entry.routineID != nil && entry.routineID == session.routineID
        case let (.run(entry), .run(run)):
            return entry.completion?.matches(run) == true
        default:
            return false
        }
    }
}
