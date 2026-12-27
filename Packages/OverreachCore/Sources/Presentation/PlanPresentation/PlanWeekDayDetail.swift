import Domain
import Foundation
import PresentationKit

extension PlanModel {
    public func weekDayDetails(inWeekStarting start: Date) -> [WeekDayDetail] {
        let start = calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start
        let rows = calendarRows(inWeekStarting: start)
        let today = CalendarDay(now, calendar: calendar)
        let read = calendarRead(for: start)
        let sessions = read?.sessions ?? calendarSessions
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            let day = CalendarDay(date, calendar: calendar)
            var activities: [WeekDayDetail.Activity] = []
            var linkedSessions = Set<UUID>()
            var linkedRuns = Set<String>()
            for row in rows where row.day == day {
                switch row {
                case let .strength(item):
                    guard let routine = item.entry.routineID else { continue }
                    let session = sessions.first {
                        $0.routineID == routine && $0.isCompleted(through: now)
                            && CalendarDay($0.startedAt, calendar: calendar) == day
                    }
                    if let session { linkedSessions.insert(session.id) }
                    let optional = declaredCalendarBlock(at: date)?.optionalRoutineIDs.contains(routine) == true
                    let state: WeekDayDetail.State = session != nil ? .done
                        : optional ? .optional : day < today && weekSessionsAvailable ? .missed : .planned
                    activities.append(.init(title: row.title, state: state))
                case let .run(item):
                    let entry = item.entry
                    guard entry.purpose != .rest, !entry.isPostponed else { continue }
                    if let completion = entry.completion {
                        linkedRuns.insert("\(completion.source.rawValue):\(completion.activityID)")
                    }
                    let state: WeekDayDetail.State = entry.completion != nil ? .done
                        : entry.isOptional ? .optional : day < today ? .missed : .planned
                    activities.append(.init(title: row.title, state: state))
                }
            }
            for session in sessions where session.isCompleted(through: now)
                && CalendarDay(session.startedAt, calendar: calendar) == day && !linkedSessions.contains(session.id) {
                activities.append(.init(title: session.name, state: .done))
            }
            if (read?.strengthDays ?? strengthRecordedDays).contains(day), !sessions.contains(where: {
                CalendarDay($0.startedAt, calendar: calendar) == day && $0.isCompleted(through: now)
            }) {
                activities.append(.init(title: RecordedSport.strength.displayName, state: .done))
            }
            activities += recordedWeekActivities(on: day, excluding: linkedRuns, read: read)
            return WeekDayDetail(day: day, activities: activities, calendar: calendar)
        }
    }

    private func recordedWeekActivities(
        on day: CalendarDay, excluding linkedRuns: Set<String>, read: CalendarWeekRead?
    ) -> [WeekDayDetail.Activity] {
        var activities: [WeekDayDetail.Activity] = []
        for run in read?.runs ?? recentRuns where CalendarDay(run.startedAt, calendar: calendar) == day
            && run.startedAt.addingTimeInterval(run.durationSeconds) <= now
            && !linkedRuns.contains("\(run.source.rawValue):\(run.id)") {
            activities.append(.init(title: run.name ?? RecordedSport.running.displayName, state: .done))
        }
        for activity in read?.cardio ?? recentCardio where CalendarDay(activity.startedAt, calendar: calendar) == day {
            let name = activity.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            activities.append(.init(title: name.flatMap { $0.isEmpty ? nil : $0 }
                ?? activity.kind.recordedSport.displayName, state: .done))
        }
        return activities
    }
}
