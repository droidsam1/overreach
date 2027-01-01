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
        var episodes: [[MenstrualEvent]] = []
        for event in events.sorted(by: { $0.day < $1.day }) {
            if let last = episodes.last?.last,
               event.day <= last.day.adding(days: 2, calendar: calendar) {
                episodes[episodes.count - 1].append(event)
            } else {
                episodes.append([event])
            }
        }
        return episodes.filter { episode in
            guard let first = episode.first, let last = episode.last else { return false }
            return last.day < stop || first.day > windowEnd
        }.flatMap { $0 }
    }
}
