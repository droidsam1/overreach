import Domain
import Foundation
import PresentationKit

extension PlanModel {
    public func calendarWeekDays(inWeekStarting start: Date) -> [PlanWeekDay] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        let read = calendarRead(for: weekStart)
        let now = now
        let progress = weekProgress(
            through: now, runs: completedCalendarRuns(through: now, recordings: read?.runs),
            weekContaining: weekStart, read: read
        )
        return progress?.days.map {
            PlanWeekDay($0, recorded: recordedSports(on: $0.day, read: read), calendar: calendar)
        } ?? []
    }
}
