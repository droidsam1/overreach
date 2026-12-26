import Domain
import Foundation

extension PlanModel {
    func recordedStrengthDays(
        _ sessions: [StrengthSession], recordings: [RecordedStrengthActivity], through now: Date
    ) -> Set<CalendarDay> {
        let sessionDates = sessions.map(\.startedAt)
        let recordingDates = recordings.filter { activity in
            activity.durationSeconds.isFinite && activity.durationSeconds >= 0
                && activity.startedAt.addingTimeInterval(activity.durationSeconds) <= now
        }.map(\.startedAt)
        return Set((sessionDates + recordingDates).map { CalendarDay($0, calendar: calendar) })
    }

    var recentCardioDays: Set<CalendarDay> {
        Set(recentCardio.map { CalendarDay($0.startedAt, calendar: calendar) })
    }

    /// Cycling and swimming recorded on a day; lifts and runs come from the week's own progress.
    func cardioSports(on day: CalendarDay) -> [RecordedSport] {
        RecordedSport.orderedUnique(Set(recentCardio.filter {
            CalendarDay($0.startedAt, calendar: calendar) == day
        }.map(\.kind.recordedSport)))
    }
}
