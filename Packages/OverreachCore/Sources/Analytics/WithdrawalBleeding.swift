import Domain
import Foundation

/// A possible withdrawal bleed is kept in the record and referrals, but cannot start a cycle.
/// Both the seven-day window and the one-day gap between flow days are heuristics.
enum WithdrawalBleeding {
    static let evidence = EvidenceReference(key: "cycle-withdrawal-bleeding", level: .heuristic)
    static let daysAfterStop = 7

    static func cycleEvents(
        _ events: [MenstrualEvent], stop: CalendarDay?, calendar: Calendar
    ) -> [MenstrualEvent] {
        guard let stop else { return events }
        let windowEnd = stop.adding(days: daysAfterStop, calendar: calendar)
        return episodes(events, calendar: calendar).filter { episode in
            guard let first = episode.first, let last = episode.last else { return false }
            return last.day < stop || first.day > windowEnd
        }.flatMap { $0 }
    }

    /// Keep a whole episode that overlaps the pause boundary for bleeding referrals.
    static func referralEvents(
        _ events: [MenstrualEvent], pause: CalendarDay?, stop: CalendarDay?,
        today: CalendarDay, calendar: Calendar
    ) -> [MenstrualEvent] {
        let past = events.filter { $0.day <= today }
        guard let pause else { return past }
        guard stop != nil else { return past.filter { $0.day >= pause } }
        return episodes(past, calendar: calendar).filter { episode in
            episode.last.map { $0.day >= pause } ?? false
        }.flatMap { $0 }
    }

    static func firstPossibleStart(
        after stop: CalendarDay, events: [MenstrualEvent], calendar: Calendar
    ) -> CalendarDay {
        let eligible = cycleEvents(events, stop: stop, calendar: calendar)
        let kept = Set(eligible.map(\.day))
        let last = events.filter { !kept.contains($0.day) && $0.day >= stop }.map(\.day).max()
        let boundary = stop.adding(days: daysAfterStop + 1, calendar: calendar)
        return max(boundary, last?.adding(days: 3, calendar: calendar) ?? boundary)
    }

    private static func episodes(_ events: [MenstrualEvent], calendar: Calendar) -> [[MenstrualEvent]] {
        var episodes: [[MenstrualEvent]] = []
        for event in events.sorted(by: { $0.day < $1.day }) {
            if let last = episodes.last?.last,
               event.day <= last.day.adding(days: 2, calendar: calendar) {
                episodes[episodes.count - 1].append(event)
            } else {
                episodes.append([event])
            }
        }
        return episodes
    }
}
