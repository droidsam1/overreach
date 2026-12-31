import Analytics
import Domain
import Foundation

/// The three retrospective comparisons of ADR-0081, assembled from one snapshot. Local, descriptive and derived
/// on every read: nothing here is stored, exported or used by a training decision.
public struct RetrospectiveObservations: Equatable, Sendable {
    public enum Series: String, CaseIterable, Sendable { case lifting, running, recovery }

    /// What a finding describes, with the unit of its numbers.
    public enum Measure: Equatable, Sendable {
        /// Completed reps on the first working set.
        case liftingReps
        /// Metres per second at similar reported effort.
        case runningSpeed
        /// Percentage points of overnight RMSSD change, compared with matched rest.
        case hrvAfterRuns, hrvAfterHeavyLegs

        /// A median this close to zero would be written as "0" with one decimal, so it is not a finding.
        public var smallestShownMedian: Double {
            // 0.05 in the shown unit; speed is shown in km/h.
            self == .runningSpeed ? 0.05 / 3.6 : 0.05
        }
    }

    /// One chronological period: exposed minus reference.
    public struct Period: Equatable, Sendable {
        public let dates: ClosedRange<CalendarDay>
        public let pairs: Int
        public let median: Double
        /// Full observed range for lifting and running, middle half for recovery.
        public let spread: ClosedRange<Double>
        public let directions: PairDirections
    }

    /// Why confirmed runs could not take part or be paired, in the order the card lists them.
    public enum SkipReason: CaseIterable, Sendable {
        case noTemperature, noCheckIn, checkInRuledOut, painReported, painUnknown, trainedEarlier
        case noSleepReading, otherSleepSource, implausibleNight, sleepBetween
        case paused, hot, tooShort, otherRunType, unfamiliar, unmatched
    }

    /// The last completed calendar quarter, so there are about four looks a year and every load date in a
    /// quarter reads the same records (ADR-0081).
    public struct Window: Equatable, Sendable {
        /// The last 90 days of that quarter, the lookback the comparisons use.
        public let first: CalendarDay
        public let last: CalendarDay
        /// The first day the following quarter's comparison is shown.
        public let nextUpdate: CalendarDay

        public init(now: Date, calendar: Calendar = .current) {
            // Quarters are Gregorian months whatever calendar the athlete uses.
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = calendar.timeZone
            var parts = gregorian.dateComponents([.year, .month], from: now)
            parts.month = ((parts.month ?? 1) - 1) / 3 * 3 + 1
            parts.day = 1
            parts.hour = 12
            let current = gregorian.date(from: parts) ?? now
            let following = gregorian.date(byAdding: .month, value: 3, to: current) ?? now
            nextUpdate = CalendarDay(following, calendar: calendar)
            last = CalendarDay(current, calendar: calendar).adding(days: -1, calendar: calendar)
            first = last.adding(days: -89, calendar: calendar)
        }
    }

    public struct Finding: Equatable, Sendable {
        public let measure: Measure
        public let earlier: Period
        public let recent: Period
    }

    public enum Absence: Equatable, Sendable {
        case readFailed, noHistory, cyclePhase, contextNotRecorded, noSleepTimes, inconsistent
        /// The matched pairs found in each period; nil when the comparison does not report them.
        case tooFewPairs(earlier: Int?, recent: Int?, skipped: [SkipReason: Int] = [:])
    }

    public enum Outcome: Equatable, Sendable {
        case observed([Finding])
        case absent(Absence)
    }

    public struct Entry: Equatable, Sendable {
        public let series: Series
        public let outcome: Outcome
    }

    public let window: Window
    /// Always one entry per series, in `Series.allCases` order.
    public let entries: [Entry]

    public static let evidence = RunningRecoveryComparison.evidence
    /// The held-out period is this many last days of the window (heuristic, fixed before looking at outcomes).
    static let recentDays = 30

    /// Largest one-sided chance, under no effect, of this many pairs falling on one side (heuristic).
    static let maximumChance = 0.11

    /// The side of zero a period's pairs support: 1 above, -1 below, 0 neither. An exact one-sided sign test
    /// over all pairs, so ties count against both sides. Under no effect, with independent pairs, both periods
    /// agree by chance at most 2 x 0.11 x 0.11 = 2.4% of the time per finding and look (1.6% at the floors).
    /// Four quarterly looks a year give at most 9.3% per finding and year (6.2% at the floors). Late-synced or
    /// edited records can still change a closed quarter (ADR-0081).
    public static func direction(of directions: PairDirections, pairs: Int) -> Int {
        if chance(atLeast: directions.higher, of: pairs) <= maximumChance { return 1 }
        return chance(atLeast: directions.lower, of: pairs) <= maximumChance ? -1 : 0
    }

    /// The probability of `count` or more heads in `trials` fair tosses.
    public static func chance(atLeast count: Int, of trials: Int) -> Double {
        var term = 1.0, tail = 0.0
        for heads in 0...max(trials, 0) {
            if heads >= count { tail += term }
            term *= Double(trials - heads) / Double(heads + 1)
        }
        return tail / (0..<max(trials, 0)).reduce(1.0) { total, _ in total * 2 }
    }
}

/// Lifting and recovery need context the app does not record yet (equipment, technique, training phase,
/// confirmed rest, sleep opportunity). A caller that has verified it supplies it here; absent means abstain.
public struct VerifiedComparisonContext: Sendable {
    public var lifting: [LiftingReadinessComparison.Observation]
    public var recovery: [PersonalRecoveryResponse.Day]

    public init(
        lifting: [LiftingReadinessComparison.Observation] = [], recovery: [PersonalRecoveryResponse.Day] = []
    ) {
        self.lifting = lifting
        self.recovery = recovery
    }
}

extension CalendarDay {
    /// The first day the personal observations compare on a load at `now`.
    public static func firstCompared(now: Date, calendar: Calendar) -> CalendarDay {
        RetrospectiveObservations.Window(now: now, calendar: calendar).first
    }
}
