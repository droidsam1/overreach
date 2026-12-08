import Domain
import Foundation

/// Places a block's undated run sessions in one week of the calendar. Pure: the same week, sessions and calendar
/// give the same days, so importing the same plan again places its runs on the same days.
///
/// - A day that already has a run, or is before `earliest`, is never used.
/// - A session that asks to avoid the day after lower-body strength never gets one (a dated strength entry whose
///   routine trains the legs). No other rule is fixed; the plan states its spacing.
/// - Preferred weekdays come first, in the plan's order; then days with no run the day before or after; then the
///   earliest day.
/// A session that fits no day is left out (`nil`), and the caller says so.
public enum RunSessionPlacement {
    public struct Request: Hashable, Sendable {
        /// Calendar weekdays, 1 = Sunday … 7 = Saturday, in order of preference.
        public var preferredWeekdays: [Int]
        public var avoidsDayAfterLowerBody: Bool

        public init(preferredWeekdays: [Int] = [], avoidsDayAfterLowerBody: Bool = false) {
            self.preferredWeekdays = preferredWeekdays
            self.avoidsDayAfterLowerBody = avoidsDayAfterLowerBody
        }
    }

    /// - Parameters:
    ///   - week: the seven days of the week, in order.
    ///   - busy: days that already have a run.
    ///   - lowerBody: days with dated lower-body strength.
    public static func days(
        for requests: [Request], week: [CalendarDay], busy: Set<CalendarDay>, lowerBody: Set<CalendarDay>,
        earliest: CalendarDay, calendar: Calendar = .current
    ) -> [CalendarDay?] {
        var taken = busy
        return requests.map { request in
            // The plan's session asked for spacing: a hard run on the day after leg strength is not compatible
            // (`ConcurrentFatigue`, ADR-0058). Dated leg strength counts as moderate: its load is not known yet.
            let afterLowerBody = { (day: CalendarDay) in
                let before = day.adding(days: -1, calendar: calendar)
                guard lowerBody.contains(before) else { return false }
                return ConcurrentFatigue.compatibility(
                    of: .init(day: day, kind: .run(hard: true)),
                    with: [.init(day: before, kind: .strength(legs: .moderate))], calendar: calendar
                ).verdict != .compatible
            }
            let candidates = week.filter { day in
                day >= earliest && !taken.contains(day) && !(request.avoidsDayAfterLowerBody && afterLowerBody(day))
            }
            let ranked = candidates.enumerated().min { lhs, rhs in
                rank(lhs.element, order: lhs.offset, request: request, taken: taken, calendar: calendar)
                    .lexicographicallyPrecedes(
                        rank(rhs.element, order: rhs.offset, request: request, taken: taken, calendar: calendar)
                    )
            }
            guard let day = ranked?.element else { return nil }
            taken.insert(day)
            return day
        }
    }

    /// Lower is better: a preferred weekday (earlier in the list first), then no run on a neighbouring day, then
    /// the earlier day.
    private static func rank(
        _ day: CalendarDay, order: Int, request: Request, taken: Set<CalendarDay>, calendar: Calendar
    ) -> [Int] {
        let weekday = calendar.component(.weekday, from: day.startDate(in: calendar))
        let preference = request.preferredWeekdays.firstIndex(of: weekday) ?? request.preferredWeekdays.count
        let neighbours = [-1, 1].filter { taken.contains(day.adding(days: $0, calendar: calendar)) }.count
        return [preference, neighbours, order]
    }
}
