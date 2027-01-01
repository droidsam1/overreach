import Domain
import Foundation

/// The fertile window, only from a positive LH test (`cycle-fertile-window`, ADR-0078,
/// `docs/design/cycle-implementation.md` S7). Never "safe days", never from dates or temperature. Pure function.
public enum FertileWindow {
    public static let evidence = EvidenceReference(key: "cycle-fertile-window", level: .limited)
    /// Heuristic: "likely fertile" from the first positive test to this many days after it.
    public static let daysAfterPositive = 2
    /// Heuristic: once that has passed, "may have been fertile" starts this many days before the test.
    public static let daysBeforePositive = 5
    /// Heuristic: no window under this age (nor from `CycleAge.upperLimit`).
    public static let minimumAge = 18
    /// Heuristic: no window when a recent cycle falls outside these lengths.
    public static let cycleLengths = 21...42
    /// Heuristic: positives on more days of one cycle than this make the tests misleading.
    public static let maximumPositiveDays = 3

    public enum Unavailable: Hashable, Sendable {
        case notNaturalCycle, incompleteData, noPositiveTest, unknownAge, under18, fromAge50, noCompleteCycle
        case cycleLengthOutOfRange
    }

    public enum Result: Hashable, Sendable {
        case likelyFertile(ClosedRange<CalendarDay>)
        case mayHaveBeenFertile(ClosedRange<CalendarDay>)
        /// Too many positives, or positive again after a negative: no window and no boundary move, with the note
        /// that PCOS and perimenopause can make these tests misleading.
        case misleadingTests
        case unavailable(Unavailable)
    }

    public static func evaluate(
        history: CycleHistory, birthYear: Int?, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false,
        calendar: Calendar = .current
    ) -> Result {
        guard mode == .naturalCycle, !pregnancyOrBreastfeeding else { return .unavailable(.notNaturalCycle) }
        guard history.isComplete else { return .unavailable(.incompleteData) }
        // Without a start there is no cycle to assign tests to.
        guard let lastStart = history.lastStart else { return .unavailable(.noCompleteCycle) }
        let tests = history.logs.filter { $0.day >= lastStart }
            .compactMap { log in log.lhTest.map { (day: log.day, result: $0) } }
        let positives = tests.filter { $0.result == .positive }.map(\.day)
        if isMisleading(tests.map(\.result)) { return .misleadingTests }
        guard let positive = positives.first else { return .unavailable(.noPositiveTest) }
        guard let age = CycleAge(birthYear: birthYear, year: history.today.year) else {
            return .unavailable(.unknownAge)
        }
        if age.years < minimumAge { return .unavailable(.under18) }
        if age.reachesUpperLimit { return .unavailable(.fromAge50) }
        let lengths = history.recent.filter { $0.answer != .missedLog }.map(\.days)
        if lengths.isEmpty { return .unavailable(.noCompleteCycle) }
        if !lengths.allSatisfy(cycleLengths.contains) { return .unavailable(.cycleLengthOutOfRange) }
        let end = positive.adding(days: daysAfterPositive, calendar: calendar)
        return history.today <= end
            ? .likelyFertile(positive...end)
            : .mayHaveBeenFertile(positive.adding(days: -daysBeforePositive, calendar: calendar)...end)
    }

    /// Positives on too many days of one cycle, or positive again after a negative. Results oldest first.
    static func isMisleading(_ results: [LHTestResult]) -> Bool {
        results.filter { $0 == .positive }.count > maximumPositiveDays || isPositiveAgain(results)
    }

    /// A positive, then a negative, then a positive.
    private static func isPositiveAgain(_ results: [LHTestResult]) -> Bool {
        results.drop { $0 != .positive }.drop { $0 == .positive }.contains(.positive)
    }
}
