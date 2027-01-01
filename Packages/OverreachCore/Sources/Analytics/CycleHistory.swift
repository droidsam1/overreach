import Domain
import Foundation

/// Cycle starts and complete lengths since the last pause, with probably missed logs flagged
/// (`docs/design/cycle-implementation.md` S4 and S5). Pure value.
public struct CycleHistory: Hashable, Sendable {
    /// Latest complete cycles the rules look at.
    public static let recentCycles = 6
    /// Heuristic: a length more than this many days over the median of the others is probably a missed log.
    public static let missedLogExcessDays = 15.0
    /// Heuristic: a length at least this many times the median of the others is probably a missed log.
    public static let missedLogRatio = 1.8

    /// The days between two cycle starts.
    public struct Length: Hashable, Sendable {
        public let start: CalendarDay
        /// The start that closes the cycle; its log holds the answer about a missed log.
        public let end: CalendarDay
        public let days: Int
        public let answer: LongCycleAnswer?
        public internal(set) var isProbablyMissedLog = false

        /// Whether to ask "Did you miss logging a period?".
        public var needsAnswer: Bool { isProbablyMissedLog && answer == nil }

        /// Whether it counts for the next-period estimate and regularity. It stays in the log either way.
        public var isUsable: Bool {
            switch answer {
            case .realCycle: true
            case .missedLog: false
            case nil: !isProbablyMissedLog
            }
        }
    }

    public let today: CalendarDay
    /// Bleeding days from the end of the last pause to `today`.
    public let events: [MenstrualEvent]
    /// Logs from the end of the last pause to `today`, oldest first.
    public let logs: [CycleDayLog]
    /// `false` after a failed read: there are then no starts or lengths to conclude from.
    public let isComplete: Bool
    /// Events eligible to establish a natural cycle start.
    public let cycleEvents: [MenstrualEvent]
    public let starts: [CalendarDay]
    /// Every complete length, oldest first.
    public let lengths: [Length]

    public init(
        events: [MenstrualEvent], logs: [CycleDayLog] = [], pausedUntil: CalendarDay? = nil,
        contraceptionStopDay: CalendarDay? = nil,
        isComplete: Bool = true,
        on today: CalendarDay, calendar: Calendar = .current
    ) {
        let kept = { (day: CalendarDay) in day <= today && (pausedUntil.map { day >= $0 } ?? true) }
        self.today = today
        self.events = events.filter { kept($0.day) }.sorted { $0.day < $1.day }
        self.logs = logs.filter { kept($0.day) }.sorted { $0.day < $1.day }
        self.isComplete = isComplete
        let eligible = WithdrawalBleeding.cycleEvents(self.events, stop: contraceptionStopDay, calendar: calendar)
        self.cycleEvents = eligible
        let starts = isComplete ? CyclePhaseEstimator.cycleStarts(events: eligible, calendar: calendar) : []
        self.starts = starts
        let answers = Dictionary(
            self.logs.compactMap { log in log.longCycle.map { (log.day, $0) } }, uniquingKeysWith: { _, last in last }
        )
        lengths = Self.flagged(
            zip(starts, starts.dropFirst()).map { start, end in
                Length(
                    start: start, end: end,
                    days: CyclePhaseEstimator.days(from: start, to: end, calendar: calendar), answer: answers[end]
                )
            }
        )
    }

    /// Earliest start after a possible withdrawal episode, including its flow days.
    public static func firstStartAfterContraception(
        stop: CalendarDay, events: [MenstrualEvent], calendar: Calendar = .current
    ) -> CalendarDay {
        WithdrawalBleeding.firstPossibleStart(after: stop, events: events, calendar: calendar)
    }

    public var lastStart: CalendarDay? { starts.last }
    public var recent: [Length] { Array(lengths.suffix(Self.recentCycles)) }
    /// Days of the usable lengths among the latest ones, oldest first.
    public var usableRecentDays: [Int] { Self.usableDays(lengths) }
    public var missedLogQuestions: [Length] { recent.filter(\.needsAnswer) }

    static func usableDays(_ lengths: [Length]) -> [Int] {
        lengths.suffix(recentCycles).filter(\.isUsable).map(\.days)
    }

    /// Flags the latest lengths, each against the median of the other latest ones (needs two or more).
    static func flagged(_ lengths: [Length]) -> [Length] {
        var result = lengths
        let window = max(0, lengths.count - recentCycles)..<lengths.count
        for index in result.indices {
            let others = window.filter { $0 != index }.map { lengths[$0].days }
            guard window.contains(index), !others.isEmpty else {
                result[index].isProbablyMissedLog = false
                continue
            }
            let usual = median(others)
            let days = Double(lengths[index].days)
            result[index].isProbablyMissedLog =
                days > usual + missedLogExcessDays || days >= missedLogRatio * usual
        }
        return result
    }

    /// Median of a non-empty list; may end in .5.
    static func median(_ values: [Int]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? Double(sorted[middle - 1] + sorted[middle]) / 2 : Double(sorted[middle])
    }

    /// Runs of consecutive days with bleeding (spotting is not an event), oldest first.
    func bleedingRuns(calendar: Calendar) -> [ClosedRange<CalendarDay>] {
        var runs: [ClosedRange<CalendarDay>] = []
        for day in events.map(\.day) {
            if let last = runs.last, day <= last.upperBound.adding(days: 1, calendar: calendar) {
                runs[runs.count - 1] = last.lowerBound...max(last.upperBound, day)
            } else {
                runs.append(day...day)
            }
        }
        return runs
    }
}
