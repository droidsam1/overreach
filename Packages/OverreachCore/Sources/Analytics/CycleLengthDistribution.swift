import Domain
import Foundation

/// The next cycle length as a distribution over whole days, updated as days pass without a period
/// (`cycle-prediction-model`, `docs/design/cycle-implementation.md` S6). No screen uses it until it passes the
/// replay of ADR-0078.
public struct CycleLengthDistribution: Hashable, Sendable {
    public static let evidence = EvidenceReference(key: "cycle-prediction-model", level: .limited)
    /// Whole lengths with any probability.
    public static let lengths = 10...90
    public static let lowerQuantile = 0.1
    public static let upperQuantile = 0.9
    /// From this cycle day the period is late.
    public static let lateFromCycleDay = 90

    /// Probability of each of `lengths`, in order.
    private var masses: [Double]

    /// The S5 baseline as a Student t with n + 2 degrees of freedom. `nil` without a length.
    public init?(lengths recent: [Int], age: CycleAge?, widened: Bool = false) {
        guard let spread = NextPeriodPrediction.spread(lengths: recent, age: age) else { return nil }
        let freedom = spread.count + NextPeriodPrediction.priorDegreesOfFreedom
        let scale = spread.scale * (widened ? NextPeriodPrediction.wideningFactor : 1)
        let cumulative = { (day: Double) in Self.studentCDF((day - spread.median) / scale, freedom: freedom) }
        let raw = Self.lengths.map { cumulative(Double($0) + 0.5) - cumulative(Double($0) - 0.5) }
        guard let normalized = Self.normalized(raw) else { return nil }
        masses = normalized
    }

    public func probability(of length: Int) -> Double {
        Self.lengths.contains(length) ? masses[length - Self.lengths.lowerBound] : 0
    }

    /// No period has started on cycle day `day`: shorter lengths get no probability. `nil` when none is left.
    public func conditioned(onCycleDay day: Int) -> CycleLengthDistribution? {
        let kept = zip(Self.lengths, masses).map { length, mass in length < day ? 0 : mass }
        guard let normalized = Self.normalized(kept) else { return nil }
        var result = self
        result.masses = normalized
        return result
    }

    /// The 10th to 90th percentile, in days after the last start.
    public var shownDays: ClosedRange<Int> {
        quantile(Self.lowerQuantile)...quantile(Self.upperQuantile)
    }

    private func quantile(_ share: Double) -> Int {
        var total = 0.0
        for (length, mass) in zip(Self.lengths, masses) {
            total += mass
            if total >= share { return length }
        }
        return Self.lengths.upperBound
    }

    /// The elapsed-day update of the S5 prediction. Late once today passes the upper day of cycle day 1.
    public static func predict(
        history: CycleHistory, birthYear: Int?, mode: CycleTrackingMode, pregnancyOrBreastfeeding: Bool = false,
        calendar: Calendar = .current
    ) -> NextPeriodPrediction.Result {
        let age = CycleAge(birthYear: birthYear, year: history.today.year)
        if let reason = NextPeriodPrediction.unavailable(
            history, age: age, mode: mode, paused: pregnancyOrBreastfeeding
        ) { return .unavailable(reason) }
        let widened = NextPeriodPrediction.score(history: history, birthYear: birthYear).isWidened
        guard let last = history.lastStart,
              let first = CycleLengthDistribution(lengths: history.usableRecentDays, age: age, widened: widened)
        else { return .unavailable(.noCompleteCycle) }
        let cycleDay = CyclePhaseEstimator.days(from: last, to: history.today, calendar: calendar) + 1
        let dayOne = NextPeriodPrediction.Range(
            days: first.shownDays, after: last, isWidened: widened, calendar: calendar
        )
        guard history.today <= dayOne.dates.upperBound, cycleDay < lateFromCycleDay,
              let now = first.conditioned(onCycleDay: cycleDay) else { return .late(dayOne) }
        return .range(
            NextPeriodPrediction.Range(days: now.shownDays, after: last, isWidened: widened, calendar: calendar)
        )
    }

    private static func normalized(_ values: [Double]) -> [Double]? {
        let total = values.reduce(0, +)
        return total > 0 ? values.map { $0 / total } : nil
    }

    /// Cumulative Student t for whole degrees of freedom (finite series, Abramowitz and Stegun 26.7.3 and 26.7.4).
    static func studentCDF(_ value: Double, freedom: Int) -> Double {
        let angle = atan(value / Double(freedom).squareRoot())
        let cosine = cos(angle)
        let isOdd = !freedom.isMultiple(of: 2)
        var term = isOdd ? cosine : 1
        var sum = 0.0
        var power = isOdd ? 1 : 0
        while power <= freedom - 2 {
            sum += term
            term *= cosine * cosine * Double(power + 1) / Double(power + 2)
            power += 2
        }
        let area = isOdd ? (angle + sin(angle) * sum) * 2 / .pi : sin(angle) * sum
        return 0.5 + area / 2
    }
}
