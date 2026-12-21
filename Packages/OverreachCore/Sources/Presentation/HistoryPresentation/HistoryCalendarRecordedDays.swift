import Domain
import Foundation
import PresentationKit
import TrainingServices

enum HistoryCalendarRecordedDays {
    struct Input {
        let sessions: [StrengthSession]
        let recordings: [RecordedStrengthActivity]
        let runs: [RunActivity]
        let cardio: [CardioActivitySummary]
        let month: CalendarDay
        let calendar: Calendar
        let through: Date
    }

    static func make(_ input: Input) -> [CalendarDay: RecordedDay] {
        var grouped: [CalendarDay: [RecordedSessionReference]] = [:]
        func add(_ date: Date, _ reference: RecordedSessionReference) {
            let day = CalendarDay(date, calendar: input.calendar)
            guard day.year == input.month.year, day.month == input.month.month, date <= input.through else { return }
            grouped[day, default: []].append(reference)
        }
        for session in input.sessions { add(session.startedAt, .strengthSession(session.id)) }
        for recording in input.recordings {
            add(recording.startedAt, .strengthRecording(source: recording.source, id: recording.id))
        }
        for run in input.runs { add(run.startedAt, .run(source: run.source, id: run.id)) }
        for activity in input.cardio {
            add(activity.startedAt, .cardio(
                source: activity.id.source, id: activity.id.activityID, sport: activity.kind.recordedSport
            ))
        }
        return Dictionary(uniqueKeysWithValues: grouped.map { ($0.key, RecordedDay(day: $0.key, sessions: $0.value)) })
    }
}

extension CalendarDay {
    /// The same day `months` months later (or earlier), for first days of a month.
    func adding(months: Int, calendar: Calendar) -> CalendarDay {
        let start = startDate(in: calendar)
        return CalendarDay(calendar.date(byAdding: .month, value: months, to: start) ?? start, calendar: calendar)
    }
}
