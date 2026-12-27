import Domain
import Foundation
import PresentationKit
import TrainingServices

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

    /// Cycling, swimming and recorded strength (logged or from a watch) on a day, as Today lists them.
    func recordedSports(on day: CalendarDay) -> [RecordedSport] {
        var sports = Set(recentCardio.filter {
            CalendarDay($0.startedAt, calendar: calendar) == day
        }.map(\.kind.recordedSport))
        // Days kept from an earlier read are not shown while the session history is unavailable, as on Today.
        if weekSessionsAvailable, strengthRecordedDays.contains(day) { sports.insert(.strength) }
        return RecordedSport.orderedUnique(sports)
    }

    func readRecentCardio(from start: Date, to end: Date) async -> [CardioActivity] {
        await SourceReader(sources: runSources).readCardioActivities(from: start, to: end).value
    }

    func recordedRunStatus(on day: CalendarDay) -> String {
        strengthRecordedDays.contains(day) ? L10n.text("Completed") : L10n.text("Run completed · no strength recorded")
    }
}
