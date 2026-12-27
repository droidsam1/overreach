import Domain
import Foundation
import TrainingServices

struct CalendarWeekRead {
    let start: Date
    let end: Date
    let runs: [RunActivity]
    let cardio: [CardioActivity]
    let sessions: [StrengthSession]
}

extension PlanModel {
    /// Read the visible week independently of the shorter analysis history.
    public func loadCalendarWeek(starting date: Date) async {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return }
        let id = UUID()
        calendarWeekReadID = id
        let end = min(interval.end, now)
        guard interval.start <= end else { return }
        let reader = SourceReader(sources: runSources)
        let (runs, _) = await reader.readPlanRuns(
            from: interval.start, to: end, choices: activityMatchChoices().runs
        )
        let cardio = await reader.readCardioActivities(from: interval.start, to: end)
        let sessions = try? await workouts.sessions(from: interval.start, to: end)
        guard !Task.isCancelled, calendarWeekReadID == id else { return }
        calendarWeekRead = CalendarWeekRead(start: interval.start, end: interval.end,
                                            runs: runs.activities, cardio: cardio.value,
                                            sessions: sessions ?? [])
    }

    func calendarRead(for date: Date) -> CalendarWeekRead? {
        guard let read = calendarWeekRead, date >= read.start, date < read.end else { return nil }
        return read
    }
}
