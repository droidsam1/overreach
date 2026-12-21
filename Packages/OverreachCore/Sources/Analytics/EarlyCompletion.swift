import Domain
import Foundation

public enum EarlyCompletion {
    public static func strength(
        _ schedule: [PlannedStrength], sessions: [StrengthSession], now: Date, calendar: Calendar
    ) -> [PlannedStrength] {
        let today = CalendarDay(now, calendar: calendar)
        let oldest = today.adding(days: -1, calendar: calendar)
        let candidates = sessions.compactMap { session -> (UUID, CalendarDay)? in
            let day = CalendarDay(session.startedAt, calendar: calendar)
            guard day >= oldest, day <= today, let routine = session.routineID, session.isCompleted(through: now),
                  !schedule.contains(where: { $0.day == day }) else { return nil }
            return (routine, day)
        }
        let matches = candidates.compactMap { routine, day -> (UUID, CalendarDay)? in
            let latest = day.adding(days: 2, calendar: calendar)
            let entries = schedule.filter { $0.routineID == routine && $0.day > day && $0.day <= latest }
            guard entries.count == 1, let entry = entries.first,
                  !sessions.contains(where: {
                      $0.routineID == routine && CalendarDay($0.startedAt, calendar: calendar) == entry.day
                  }) else { return nil }
            return (entry.id, day)
        }
        return schedule.map { entry in
            guard let (_, day) = matches.first(where: { $0.0 == entry.id }),
                  matches.count(where: { $0.0 == entry.id || $0.1 == day }) == 1 else { return entry }
            return PlannedStrength(id: entry.id, day: day, routineID: entry.routineID,
                                   originalDay: entry.originalDay ?? entry.day)
        }
    }

    public static func run(
        _ entry: PlannedRun, completion: PlannedRunCompletion, calendar: Calendar
    ) -> PlannedRun {
        let day = CalendarDay(completion.startedAt, calendar: calendar)
        guard day < entry.day else { return entry.updatingCompletion(completion) }
        return PlannedRun(
            id: entry.id, day: day, purpose: entry.purpose, durationMinutes: entry.durationMinutes,
            distanceMeters: entry.distanceMeters, completion: completion, prescription: entry.prescription,
            originalDay: entry.originalDay ?? entry.day, isOptional: entry.isOptional
        )
    }
}
