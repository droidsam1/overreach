import Domain
import Foundation
import TrainingServices

struct CalendarWeekRead {
    let start: Date
    let end: Date
    let runs: [RunActivity]
    let cardio: [CardioActivity]
    let sessions: [StrengthSession]
    let strengthDays: Set<CalendarDay>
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
        let sessions = try? await workouts.completeSessions(from: interval.start, to: end)
        let recordings = await recordedStrength?.strengthActivities(from: interval.start, to: end) ?? []
        guard !Task.isCancelled, calendarWeekReadID == id else { return }
        let completed = (sessions ?? []).filter { $0.isCompleted(through: now) }
        let strengthDays = recordedStrengthDays(completed, recordings: recordings, through: now)
        calendarWeekRead = CalendarWeekRead(start: interval.start, end: interval.end,
                                            runs: runs.activities, cardio: cardio.value,
                                            sessions: sessions ?? [], strengthDays: strengthDays)
    }

    func calendarRead(for date: Date) -> CalendarWeekRead? {
        guard let read = calendarWeekRead, date >= read.start, date < read.end else { return nil }
        return read
    }

    func recordedSports(on day: CalendarDay, read: CalendarWeekRead?) -> [RecordedSport] {
        guard let read else { return recordedSports(on: day) }
        var sports = Set(read.cardio.filter {
            CalendarDay($0.startedAt, calendar: calendar) == day
        }.map(\.kind.recordedSport))
        if read.strengthDays.contains(day) { sports.insert(.strength) }
        return RecordedSport.orderedUnique(sports)
    }
}
