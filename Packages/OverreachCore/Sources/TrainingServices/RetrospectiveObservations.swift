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
    }

    public struct Finding: Equatable, Sendable {
        public let measure: Measure
        public let earlier: Period
        public let recent: Period
    }

    public enum Absence: Equatable, Sendable {
        case readFailed, noHistory, cyclePhase, contextNotRecorded, noSleepTimes, inconsistent
        /// The matched pairs found in each period; nil when the comparison does not report them.
        case tooFewPairs(earlier: Int?, recent: Int?)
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
