import Domain
import Foundation
import PresentationKit

extension PlanModel {
    public func calendarWeekDays(inWeekStarting start: Date) -> [PlanWeekDay] {
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        let now = now
        let progress = weekProgress(
            through: now, runs: completedCalendarRuns(through: now), weekContaining: weekStart
        )
        return progress?.days.map { PlanWeekDay($0, recorded: recordedSports(on: $0.day), calendar: calendar) } ?? []
    }
}
