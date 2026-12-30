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

    /// Confirmed runs that could not take part, by the first thing missing or ruling them out.
    public struct SkippedRuns: Equatable, Sendable {
        public var noTemperature = 0
        public var noCheckIn = 0
        public var checkInRuledOut = 0
        public var trainedEarlier = 0

        public init(noTemperature: Int = 0, noCheckIn: Int = 0, checkInRuledOut: Int = 0, trainedEarlier: Int = 0) {
            self.noTemperature = noTemperature
            self.noCheckIn = noCheckIn
            self.checkInRuledOut = checkInRuledOut
            self.trainedEarlier = trainedEarlier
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
        case tooFewPairs(earlier: Int?, recent: Int?, skipped: SkippedRuns = .init())
    }

    public enum Outcome: Equatable, Sendable {
        case observed([Finding])
        case absent(Absence)
    }

    public struct Entry: Equatable, Sendable {
        public let series: Series
        public let outcome: Outcome
    }

    /// Always one entry per series, in `Series.allCases` order.
    public let entries: [Entry]

    public static let evidence = RunningRecoveryComparison.evidence
    /// The held-out period is this many most recent days (heuristic, fixed before looking at outcomes).
    static let recentDays = 30

    /// Largest one-sided chance, under no effect, of this many pairs falling on one side (heuristic).
    static let maximumChance = 0.11

    /// The side of zero a period's pairs support: 1 above, -1 below, 0 neither. An exact one-sided sign test
    /// over all pairs, so ties count against both sides. Under no effect, with independent pairs, both periods
    /// agree by chance at most 2 x 0.11 x 0.11 = 2.4% of the time per finding (ADR-0081).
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
