import Domain
import Foundation
import TrainingServices

extension HistoryModel {
    /// Facts from the complete, unfiltered list. Search and activity filters only change `rows`.
    public func recordedDays(calendar: Calendar = .current) -> [RecordedDay] {
        var grouped: [CalendarDay: [RecordedSessionReference]] = [:]
        for row in timeline {
            let day = CalendarDay(row.date, calendar: calendar)
            let reference: RecordedSessionReference?
            switch row {
            case let .session(summary): reference = .strengthSession(summary.id)
            case let .recording(activity):
                reference = .strengthRecording(source: activity.recordingID.source, id: activity.recordingID.id)
            case let .run(activity): reference = .run(source: activity.original.source, id: activity.original.id)
            case let .cardio(activity):
                reference = .cardio(
                    source: activity.id.source, id: activity.id.activityID, sport: activity.kind.recordedSport
                )
            case .walk: reference = nil
            }
            if let reference { grouped[day, default: []].append(reference) }
        }
        return grouped.keys.sorted().map { day in RecordedDay(day: day, sessions: grouped[day] ?? []) }
    }
}
