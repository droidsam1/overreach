import Domain
import Foundation
import PresentationKit
import TrainingServices

enum TodayWeekCompletedSessions {
    static func recordedDays(
        record: TrainingRecord, goal: TrainingGoal?, from: CalendarDay, through: Date, calendar: Calendar
    ) -> [RecordedDay] {
        var sessionsByDay = Dictionary(
            uniqueKeysWithValues: record.recordedDays(from: from, through: through, calendar: calendar)
                .map { ($0.day, $0.sessions) }
        )
        let linkedCompletions = (goal?.scheduledRuns ?? []).compactMap(\.completion)
        let missingRunSnapshots = linkedCompletions.filter { completion in
            !record.runs.contains(where: completion.matches)
        }.map { completion in
            RunActivity(
                id: completion.activityID, source: completion.source, startedAt: completion.startedAt,
                durationSeconds: completion.durationSeconds, distanceMeters: completion.distanceMeters ?? 0
            )
        }
        for run in missingRunSnapshots where run.startedAt >= from.startDate(in: calendar)
            && run.startedAt <= through && run.durationSeconds.isFinite && run.durationSeconds >= 0
            && run.startedAt.addingTimeInterval(run.durationSeconds) <= through {
            let day = CalendarDay(run.startedAt, calendar: calendar)
            sessionsByDay[day, default: []].append(.run(source: run.source, id: run.id))
        }
        return sessionsByDay.keys.sorted().map { RecordedDay(day: $0, sessions: sessionsByDay[$0] ?? []) }
    }

    static func make(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date, calendar: Calendar
    ) -> [TodayCompletedSession] {
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        let dateStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        let recordedSportsByDay = Dictionary(uniqueKeysWithValues: recordedDays(
            record: snapshot.record, goal: goal,
            from: CalendarDay(weekInterval.start, calendar: calendar), through: now, calendar: calendar
        ).map { ($0.day, $0.recordedSports) })
        let completedStrength = snapshot.allSessions.filter { session in
            session.isCompleted(through: now)
                && session.startedAt >= weekInterval.start && session.startedAt < weekInterval.end
        }.map { session in
            (session.startedAt, TodayCompletedSession(
                id: "strength:\(session.id)", title: session.name,
                date: session.startedAt.formatted(dateStyle), reference: .strength(session.id),
                day: CalendarDay(session.startedAt, calendar: calendar), routineID: session.routineID,
                recordedSports: recordedSportsByDay[CalendarDay(session.startedAt, calendar: calendar)] ?? []
            ))
        }
        let linkedCompletions = (goal?.scheduledRuns ?? []).compactMap(\.completion)
        let missingRunSnapshots = linkedCompletions.filter { completion in
            !snapshot.record.runs.contains(where: completion.matches)
        }.map { completion in
            RunActivity(
                id: completion.activityID, source: completion.source, startedAt: completion.startedAt,
                durationSeconds: completion.durationSeconds, distanceMeters: completion.distanceMeters ?? 0
            )
        }
        let completedRuns = (snapshot.record.runs + missingRunSnapshots).filter { run in
            guard run.durationSeconds.isFinite, run.durationSeconds >= 0 else { return false }
            let end = run.startedAt.addingTimeInterval(run.durationSeconds)
            return run.startedAt >= weekInterval.start && run.startedAt < weekInterval.end && end <= now
        }.map { run in
            (run.startedAt, TodayCompletedSession(
                id: "run:\(run.source.rawValue):\(run.id)", title: run.name ?? L10n.text("Run"),
                date: run.startedAt.formatted(dateStyle), reference: .run(run),
                day: CalendarDay(run.startedAt, calendar: calendar), routineID: nil,
                recordedSports: recordedSportsByDay[CalendarDay(run.startedAt, calendar: calendar)] ?? []
            ))
        }
        return (completedStrength + completedRuns).sorted { $0.0 > $1.0 }.map(\.1)
    }
}
