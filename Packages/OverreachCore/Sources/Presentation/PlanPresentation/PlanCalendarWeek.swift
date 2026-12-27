import Domain
import Foundation
import PresentationKit
import TrainingServices

extension PlanModel {
    public func calendarWeekDays(inWeekStarting start: Date) -> [PlanWeekDay] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        let rows = calendarRows(inWeekStarting: weekStart)
        let today = CalendarDay(now, calendar: calendar)
        let read = calendarRead(for: weekStart)
        let runs = completedCalendarRuns(through: now, recordings: read?.runs)
        let runDays = Set(runs.map { CalendarDay($0.startedAt, calendar: calendar) })
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: weekStart) else { return nil }
            let day = CalendarDay(date, calendar: calendar)
            let dayRows = rows.filter { $0.day == day && !$0.isRest && !$0.isPostponed }
            let hasStrength = dayRows.contains { if case .strength = $0 { true } else { false } }
            let hasRun = dayRows.contains { if case .run = $0 { true } else { false } }
            let ran = runDays.contains(day)
            let recorded = recordedSports(on: day, read: read)
            let sports = ran ? RecordedSport.orderedUnique(Set(recorded).union([.running])) : recorded
            var runBadge = hasStrength ? calendarRunBadge(dayRows, isPast: day < today, ran: ran) : nil
            var state: WeekDayState = if hasStrength {
                .plannedStrength
            } else if hasRun {
                .plannedRun
            } else if day < today {
                .restImplied
            } else {
                .empty
            }
            if !hasStrength {
                state = WeekProgress.Day.showingRecordings(state, recorded: sports)
                // A recorded lift takes the circle, so a run still to do (or missed) moves to the badge.
                if state == .strengthDone {
                    let badge = calendarRunBadge(dayRows, isPast: day < today, ran: ran)
                    runBadge = badge == .done ? nil : badge
                }
            }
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

    /// The run beside a lift, by the same rule as the week strip: a skipped optional run leaves no badge.
    private func calendarRunBadge(_ rows: [HybridCalendarRow], isPast: Bool, ran: Bool) -> WeekRunBadge? {
        let runs = rows.compactMap { if case let .run(row) = $0 { row.entry } else { nil } }
        if ran || runs.contains(where: { $0.completion != nil }) { return .done }
        if runs.contains(where: { !$0.isOptional }) { return isPast ? .missed : .pending }
        return runs.isEmpty || isPast ? nil : .optional
    }
}
