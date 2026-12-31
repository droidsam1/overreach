import Domain
import Foundation

/// The next period as a range of days, never one day (`cycle-prediction-interval`, ADR-0078,
/// `docs/design/cycle-implementation.md` S5). Pure functions.
public enum NextPeriodPrediction {
    public static let evidence = EvidenceReference(key: "cycle-prediction-interval", level: .limited)

    /// Heuristic: prior spread of cycle lengths, in days, at `narrowPriorAges`.
    public static let narrowPriorDeviation = 4.0
    /// Heuristic: prior spread at other and unknown ages.
    public static let widePriorDeviation = 5.0
    public static let narrowPriorAges = 26...41
    /// Heuristic: weight of the prior spread.
    public static let priorWeight = 3.0
    /// Heuristic: degrees of freedom of the prior, added to the number of lengths.
    public static let priorDegreesOfFreedom = 2
    /// Student t, one-sided 0.90, for 1…6 lengths (3…8 degrees of freedom): an 80 % range.
    public static let intervalT = [1.638, 1.533, 1.476, 1.440, 1.415, 1.397]
    /// Heuristic: a widened range has its half-width times this, once.
    public static let wideningFactor = 1.5
    /// Heuristic: predictions scored before widening can change, and the window of the hit count.
    public static let scoredWindow = 12
    /// Heuristic: with this many hits or fewer in the window the range is widened.
    public static let widenAtOrBelow = 6
    /// Heuristic: with this many hits or more in the window the widening stops.
    public static let narrowAtOrAbove = 8

    public struct Range: Hashable, Sendable {
        /// Days after the last start.
        public let days: ClosedRange<Int>
        public let dates: ClosedRange<CalendarDay>
        public let isWidened: Bool

        init(days: ClosedRange<Int>, after start: CalendarDay, isWidened: Bool, calendar: Calendar) {
            self.days = days
            dates = start.adding(days: days.lowerBound, calendar: calendar)
                ... start.adding(days: days.upperBound, calendar: calendar)
            self.isWidened = isWidened
        }
    }

    public enum Unavailable: Hashable, Sendable {
        case notNaturalCycle, fromAge50, noCompleteCycle, incompleteData
    }

    public enum Result: Hashable, Sendable {
        case range(Range)
        /// Today is after the range. It carries the passed range: it is not a new date.
        case late(Range)
        case unavailable(Unavailable)
    }

    /// How the earlier predictions did, recomputed from the log.
    public struct Score: Hashable, Sendable {
        /// Hits among the latest `scored` predictions.
        public let recentHits: Int
        /// Predictions in the window, at most `scoredWindow`.
        public let scored: Int
        public let isWidened: Bool
    }

    public struct Forecast: Hashable, Sendable {
        public let result: Result
        public let score: Score
    }

    public static func predict(
        history: CycleHistory, birthYear: Int?, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false,
        calendar: Calendar = .current
    ) -> Forecast {
        let score = score(history: history, birthYear: birthYear)
        let age = CycleAge(birthYear: birthYear, year: history.today.year)
        if let reason = unavailable(history, age: age, mode: mode, paused: pregnancyOrBreastfeeding) {
            return Forecast(result: .unavailable(reason), score: score)
        }
        guard let last = history.lastStart,
              let days = days(lengths: history.usableRecentDays, age: age, widened: score.isWidened)
        else { return Forecast(result: .unavailable(.noCompleteCycle), score: score) }
        let range = Range(days: days, after: last, isWidened: score.isWidened, calendar: calendar)
        let result: Result = history.today > range.dates.upperBound ? .late(range) : .range(range)
        return Forecast(result: result, score: score)
    }

    static func unavailable(
        _ history: CycleHistory, age: CycleAge?, mode: CycleTrackingMode, paused: Bool
    ) -> Unavailable? {
        if mode != .naturalCycle || paused { return .notNaturalCycle }
        if age?.reachesUpperLimit == true { return .fromAge50 }
        if !history.isComplete { return .incompleteData }
        return history.usableRecentDays.isEmpty ? .noCompleteCycle : nil
    }

    /// Days after the last start for up to `CycleHistory.recentCycles` lengths; `nil` with none.
    public static func days(lengths: [Int], age: CycleAge?, widened: Bool = false) -> ClosedRange<Int>? {
        guard let spread = spread(lengths: lengths, age: age) else { return nil }
        let count = min(lengths.count, intervalT.count)
        let half = intervalT[count - 1] * spread.scale * (widened ? wideningFactor : 1)
        return Int((spread.median - half).rounded(.down))...Int((spread.median + half).rounded(.up))
    }

    /// Location and scale `s·√(1+1/n)` of the next length.
    struct Spread {
        let median: Double
        let scale: Double
        let count: Int
    }

    static func spread(lengths: [Int], age: CycleAge?) -> Spread? {
        let recent = Array(lengths.suffix(CycleHistory.recentCycles))
        guard !recent.isEmpty else { return nil }
        let median = CycleHistory.median(recent)
        let prior = age.map { narrowPriorAges.contains($0.years) } == true ? narrowPriorDeviation : widePriorDeviation
        let squares = recent.reduce(0.0) { $0 + pow(Double($1) - median, 2) }
        let variance = (priorWeight * prior * prior + squares) / Double(recent.count + priorDegreesOfFreedom)
        let scale = (variance * (1 + 1 / Double(recent.count))).squareRoot()
        return Spread(median: median, scale: scale, count: recent.count)
    }

    /// Walk-forward: every usable length with an earlier one is predicted from the ones before it, against the
    /// unwidened range.
    public static func score(history: CycleHistory, birthYear: Int?) -> Score {
        let lengths = history.lengths
        var hits: [Bool] = []
        var widened = false
        for index in lengths.indices.dropFirst() {
            let actual = CycleHistory.flagged(Array(lengths[...index]))[index]
            let age = CycleAge(birthYear: birthYear, year: actual.start.year)
            let earlier = CycleHistory.usableDays(CycleHistory.flagged(Array(lengths[..<index])))
            guard actual.isUsable, age?.reachesUpperLimit != true,
                  let predicted = days(lengths: earlier, age: age) else { continue }
            hits.append(predicted.contains(actual.days))
            guard hits.count >= scoredWindow else { continue }
            let recent = hits.suffix(scoredWindow).filter { $0 }.count
            if recent <= widenAtOrBelow { widened = true }
            if recent >= narrowAtOrAbove { widened = false }
        }
        let window = hits.suffix(scoredWindow)
        return Score(recentHits: window.filter { $0 }.count, scored: window.count, isWidened: widened)
    }
}
