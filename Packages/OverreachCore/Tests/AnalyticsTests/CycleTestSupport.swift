import Analytics
import Domain
import Foundation

/// Cycle histories built from lengths, around a fixed day.
enum CycleFixture {
    static let calendar = Calendar(identifier: .gregorian)
    static let today = CalendarDay(year: 2026, month: 12, day: 1)

    static func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }

    /// The birth year of someone this old today, by the rule that subtracts one (S1).
    static func birthYear(age: Int) -> Int { today.year - age - 1 }

    static func bleeding(_ offsets: some Sequence<Int>) -> [MenstrualEvent] {
        offsets.map { MenstrualEvent(day: day($0), flow: .medium) }
    }

    /// Start offsets for cycles of the given lengths, the last start at `lastStart`.
    static func starts(_ lengths: [Int], lastStart: Int) -> [Int] {
        var result = [lastStart]
        for length in lengths.reversed() { result.insert(result[0] - length, at: 0) }
        return result
    }

    static func history(
        _ lengths: [Int], lastStart: Int = -5, logs: [CycleDayLog] = [], isComplete: Bool = true,
        pausedUntil: CalendarDay? = nil, on today: CalendarDay = CycleFixture.today
    ) -> CycleHistory {
        CycleHistory(
            events: bleeding(starts(lengths, lastStart: lastStart)), logs: logs, pausedUntil: pausedUntil,
            isComplete: isComplete, on: today, calendar: calendar
        )
    }
}
