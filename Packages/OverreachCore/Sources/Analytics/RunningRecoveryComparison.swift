import Domain
import Foundation

/// Local, descriptive comparison of running speed at comparable effort or heart rate after two prior recovery
/// states. It predicts nothing and never changes pace advice (`personal-comparable-observations`, heuristic).
public enum RunningRecoveryComparison {
    public static let evidence = EvidenceReference(key: "personal-comparable-observations", level: .heuristic)

    public enum Signal: Hashable, Sendable {
        case sleepHours, restingPulse, hrv(HRVSeriesID), energy, soreness
    }

    /// A recovery value for one local day, with the time it became available.
    public struct Reading: Sendable {
        public let signal: Signal
        public let value: Double
        public let day: CalendarDay
        public let availableAt: Date
        public let source: String

        public init(signal: Signal, value: Double, day: CalendarDay, availableAt: Date, source: String) {
            self.signal = signal
            self.value = value
            self.day = day
            self.availableAt = availableAt
            self.source = source
        }
    }

    /// Confirmed identity of the route (or treadmill grade), heart rate sensor and training phase.
    public struct Context: Hashable, Sendable {
        public let route: String
        public let sensorID: String
        public let phase: String
        /// The confirmed phase of a recorded natural cycle; nil only when no natural cycle is recorded.
        /// An unknown phase or changed hormonal context makes the observation ineligible.
        public let cyclePhase: String?

        public init(route: String, sensorID: String, phase: String, cyclePhase: String? = nil) {
            self.route = route
            self.sensorID = sensorID
            self.phase = phase
            self.cyclePhase = cyclePhase
        }

        var ignoringCyclePhase: Context { Context(route: route, sensorID: sensorID, phase: phase) }
    }

    public struct Observation: Sendable {
        public let run: RunActivity
        /// Carries the athlete-confirmed protocol name and comparability answers, and the reported effort.
        public let report: RunEffortReport
        public let context: Context?
        /// False unless recent fitness is confirmed comparable, or when illness, pain, travel, unusual stress,
        /// competing sessions or cycle context prevent a match.
        public let contextEligible: Bool
        public let temperatureCelsius: Double?
        public let humidityPercent: Double?
        /// The steady submaximal segment. Only the heart rate anchor needs it.
        public let segment: ComparableRunningHeartRate.Segment?
        public let readings: [Reading]

        public init(
            run: RunActivity, report: RunEffortReport, context: Context?, contextEligible: Bool,
            temperatureCelsius: Double?, humidityPercent: Double? = nil,
            segment: ComparableRunningHeartRate.Segment? = nil, readings: [Reading]
        ) {
            self.run = run
            self.report = report
            self.context = context
            self.contextEligible = contextEligible
            self.temperatureCelsius = temperatureCelsius
            self.humidityPercent = humidityPercent
            self.segment = segment
            self.readings = readings
        }
    }

    /// What is held comparable while speed is described.
    public enum Anchor: Sendable { case effort, heartRate }

    /// One prespecified anchor, signal, source and contrast. Values outside both bands are excluded.
    public struct Contract: Sendable {
        public let anchor: Anchor
        public let signal: Signal
        public let source: String
        public let exposed: ClosedRange<Double>
        public let reference: ClosedRange<Double>

        public init(
            anchor: Anchor, signal: Signal, source: String,
            exposed: ClosedRange<Double>, reference: ClosedRange<Double>
        ) {
            self.anchor = anchor
            self.signal = signal
            self.source = source
            self.exposed = exposed
            self.reference = reference
        }
    }

    public enum Exclusion: String, Error, Hashable, Sendable {
        case duplicate, incomplete, interrupted, unconfirmed, context, weather, hot, effort, heartRate
        case unfamiliar, reading, outsideContrast, unmatched
    }

    /// Paired speed differences in metres per second, exposed minus reference.
    public struct Spread: Equatable, Sendable {
        public let median: Double
        public let range: ClosedRange<Double>
    }

    public struct Result: Sendable {
        public let eligibleExposed: Int
        public let eligibleReference: Int
        public let pairs: Int
        /// First and last local day of the matched runs; nil without a pair.
        public let dates: ClosedRange<CalendarDay>?
        public let directions: PairDirections
        /// Nil unless both periods reach their pair floor.
        public fileprivate(set) var speedDifferences: Spread?
        public let exclusions: [Exclusion: Int]
        /// The reason each run was rejected before matching, keyed by "source:id".
        public let excludedRuns: [String: Exclusion]
    }

    public struct Evaluation: Sendable {
        public let discovery: Result
        public let heldOut: Result
    }

    public static let minimumDiscoveryPairs = 12
    public static let minimumHeldOutPairs = 6

    /// Discovery uses days before `split`, held-out days after it. The split day is the gap.
    public static func evaluate(
        _ observations: [Observation], contract: Contract, through cutoff: Date,
        split: CalendarDay, calendar: Calendar
    ) -> Evaluation {
        let today = CalendarDay(cutoff, calendar: calendar)
        let start = today.adding(days: -89, calendar: calendar)
        let recent = observations.filter {
            let day = CalendarDay($0.run.startedAt, calendar: calendar)
            return day >= start && day <= today
        }
        let screened = screen(recent, contract: contract, through: cutoff, calendar: calendar)
        var discovery = compare(screened.filter { $0.day < split }, contract: contract)
        var heldOut = compare(screened.filter { $0.day > split }, contract: contract)
        if discovery.pairs < minimumDiscoveryPairs || heldOut.pairs < minimumHeldOutPairs {
            discovery.speedDifferences = nil
            heldOut.speedDifferences = nil
        }
        return Evaluation(discovery: discovery, heldOut: heldOut)
    }

    private struct Pair {
        let left: Candidate
        let right: Candidate
        let distance: TimeInterval
    }

    /// Nearest date first, without replacement, never ranking on the outcome.
    private static func compare(_ screened: [Screened], contract: Contract) -> Result {
        var excluded: [Exclusion: Int] = [:]
        var rejected: [String: Exclusion] = [:]
        var candidates: [Candidate] = []
        for item in screened {
            switch item.outcome.flatMap({ contrast($0, contract: contract) }) {
            case let .success(value): candidates.append(value)
            case let .failure(reason):
                excluded[reason, default: 0] += 1
                if reason != .duplicate { rejected[item.id] = reason }
            }
        }
        let exposed = candidates.filter(\.exposed)
        let reference = candidates.filter { !$0.exposed }
        let possible = exposed.flatMap { left in
            reference.compactMap { right -> Pair? in
                let distance = abs(right.startedAt.timeIntervalSince(left.startedAt))
                guard distance <= 14 * 86_400, comparable(left, right) else { return nil }
                return Pair(left: left, right: right, distance: distance)
            }
        }.sorted { ($0.distance, $0.left.id, $0.right.id) < ($1.distance, $1.left.id, $1.right.id) }
        var used: Set<String> = []
        // A day's reading can contribute once, even with two runs on that day.
        var usedDays: Set<CalendarDay> = []
        var differences: [Double] = []
        for pair in possible {
            guard !used.contains(pair.left.id), !used.contains(pair.right.id),
                  !usedDays.contains(pair.left.day), !usedDays.contains(pair.right.day),
                  pair.left.day != pair.right.day else { continue }
            used.formUnion([pair.left.id, pair.right.id])
            usedDays.formUnion([pair.left.day, pair.right.day])
            differences.append(pair.left.speed - pair.right.speed)
        }
        let unmatched = candidates.count - used.count
        if unmatched > 0 { excluded[.unmatched] = unmatched }
        let dates = usedDays.min().flatMap { first in usedDays.max().map { first...$0 } }
        return Result(
            eligibleExposed: exposed.count, eligibleReference: reference.count, pairs: differences.count,
            dates: dates, directions: PairDirections(differences),
            speedDifferences: spread(differences), exclusions: excluded, excludedRuns: rejected
        )
    }

    private static func comparable(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        let durationRatio = max(lhs.duration, rhs.duration) / min(lhs.duration, rhs.duration)
        guard lhs.key == rhs.key, durationRatio <= 1.15,
              abs(lhs.anchorValue - rhs.anchorValue) <= lhs.anchorTolerance else { return false }
        guard let left = lhs.temperature, let right = rhs.temperature else {
            return lhs.temperature == nil && rhs.temperature == nil
        }
        return abs(left - right) <= 5
    }

    private static func spread(_ values: [Double]) -> Spread? {
        guard let median = PerformanceComparison.median(values), let low = values.min(), let high = values.max()
        else { return nil }
        return Spread(median: median, range: low...high)
    }
}
