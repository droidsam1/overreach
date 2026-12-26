import Domain
import Foundation
import PresentationKit

extension PlanModel {
    public func calendarWeekDays(inWeekStarting start: Date) -> [PlanWeekDay] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        let rows = calendarRows(inWeekStarting: weekStart)
        let today = CalendarDay(now, calendar: calendar)
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else { return nil }
            let day = CalendarDay(date, calendar: calendar)
            let dayRows = rows.filter { $0.day == day && !$0.isRest && !$0.isPostponed }
            let hasStrength = dayRows.contains { if case .strength = $0 { true } else { false } }
            let hasRun = dayRows.contains { if case .run = $0 { true } else { false } }
            let hasRequiredRun = dayRows.contains {
                if case let .run(row) = $0 { !row.entry.isOptional } else { false }
            }
            let runBadge: WeekRunBadge? = hasStrength && hasRun ? (hasRequiredRun ? .pending : .optional) : nil
            let sports = cardioSports(on: day)
            var state: WeekDayState = if hasStrength {
                .plannedStrength
            } else if hasRun {
                .plannedRun
            } else if day < today {
                .restImplied
            } else {
                .empty
            }
            if !sports.isEmpty, state == .restImplied || state == .empty { state = .cardioDone }
            let format = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            let initial = date.formatted(format.weekday(.narrow))
            let weekday = date.formatted(format.weekday(.wide))
            return PlanWeekDay(
                id: day, initial: initial, state: state, isToday: day == today,
                accessibilityLabel: state.accessibilityLabel(
                    weekday: weekday, isToday: day == today, recorded: sports, runBadge: runBadge
                ),
                runBadge: runBadge, recordedSports: sports
            )
        }
    }
}
