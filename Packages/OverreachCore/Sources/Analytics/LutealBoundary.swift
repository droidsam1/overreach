import Domain
import Foundation

/// The follicular/luteal boundary and the next period from a positive LH test (`cycle-retrospective-ovulation`,
/// ADR-0078, `docs/design/cycle-implementation.md` S7). Never a fertile window. Pure functions.
public enum LutealBoundary {
    public static let evidence = EvidenceReference(key: "cycle-retrospective-ovulation", level: .limited)
    /// Heuristic: the luteal days start this many days after the first positive test.
    public static let daysAfterPositive = 2
    /// Heuristic: the note waits until "likely fertile" has ended.
    public static let noteDaysAfterPositive = FertileWindow.daysAfterPositive + 1
    /// Days from the positive test to the next period until enough personal lengths exist: 13.4 ± 1.2816 · 2.4,
    /// rounded outwards.
    public static let priorDays = 10...17
    /// Centre of `priorDays` before rounding.
    public static let priorLength = 13.4
    /// Prior spread of the personal luteal lengths, in days.
    public static let priorDeviation = 2.4
    /// Personal luteal lengths needed before they replace `priorDays`.
    public static let personalLengthsNeeded = 3

    /// The first positive test of the current cycle. `nil` outside a natural cycle, while paused, after a failed
    /// read, without one, or when the tests are misleading.
    public static func positive(
        history: CycleHistory, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false
    ) -> CalendarDay? {
        guard mode == .naturalCycle, !pregnancyOrBreastfeeding, let start = history.lastStart else { return nil }
        return firstPositive(in: history.logs, from: start, before: nil)
    }

    /// The first positive test of the cycle that runs from `start` up to `end`, unless its tests are misleading.
    static func firstPositive(in logs: [CycleDayLog], from start: CalendarDay, before end: CalendarDay?)
        -> CalendarDay? {
        let tests = logs.filter { log in log.day >= start && (end.map { log.day < $0 } ?? true) }
            .sorted { $0.day < $1.day }
            .compactMap { log in log.lhTest.map { (day: log.day, result: $0) } }
        guard !FertileWindow.isMisleading(tests.map(\.result)) else { return nil }
        return tests.first { $0.result == .positive }?.day
    }

    /// Days from the positive test to the next start, of the latest complete cycles that have one, oldest first.
    /// Older cycles are never flagged as probably missed, so they are not read. A cycle left out for a probably
    /// missed log gives none.
    static func personalLengths(history: CycleHistory, calendar: Calendar) -> [Int] {
        let lengths = history.recent.filter(\.isUsable).compactMap { length -> Int? in
            firstPositive(in: history.logs, from: length.start, before: length.end)
                .map { CyclePhaseEstimator.days(from: $0, to: length.end, calendar: calendar) }
        }
        return lengths
    }

    /// Range of days from the positive test to the next period.
    static func daysToNextPeriod(personal: [Int]) -> ClosedRange<Int> {
        guard personal.count >= personalLengthsNeeded,
              let spread = NextPeriodPrediction.spread(lengths: personal, prior: priorDeviation)
        else { return priorDays }
        return NextPeriodPrediction.days(spread)
    }

    /// The single expected start the late luteal days are counted back from: the centre of the range, rounded.
    static func expectedDaysToNextPeriod(personal: [Int]) -> Int {
        personal.count >= personalLengthsNeeded
            ? Int(CycleHistory.median(personal).rounded()) : Int(priorLength.rounded())
    }
}
