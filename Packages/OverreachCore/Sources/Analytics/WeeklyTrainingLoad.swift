import Domain
import Foundation

/// Resting and maximum heart rate, used to turn a run's average heart rate into an effort estimate.
public struct HeartRateReserve: Hashable, Sendable {
    public let resting: Double
    public let maximum: Double

    /// `nil` unless both values are plausible and resting is below maximum.
    public init?(resting: Double?, maximum: Double?) {
        guard let resting, let maximum, resting.isFinite, maximum.isFinite,
              (25...120).contains(resting), (100...240).contains(maximum), resting < maximum else { return nil }
        self.resting = resting
        self.maximum = maximum
    }

    /// Fraction of the reserve used at `heartRate`, capped at 1. `nil` for implausible readings or ones at rest.
    public func fraction(at heartRate: Double) -> Double? {
        guard heartRate.isFinite, heartRate > resting, heartRate <= maximum * 1.1 else { return nil }
        return min(1, (heartRate - resting) / (maximum - resting))
    }

    /// Age-predicted maximum heart rate, 208 − 0.7 × age (Tanaka et al. 2001). A population estimate: individual
    /// maxima scatter around it by about ±10 bpm.
    public static func predictedMaximum(age: Int) -> Double? {
        guard (12...100).contains(age) else { return nil }
        return 208 - 0.7 * Double(age)
    }
}

/// One lifting session or run in the weekly comparison, in Foster's session-RPE units (effort × minutes).
public struct SessionLoad: Hashable, Sendable {
    public enum Effort: Hashable, Sendable {
        /// The athlete rated it (session RPE, or every working set's RPE).
        case recorded(Double)
        /// Estimated from the run's average heart rate against the heart-rate reserve.
        case heartRate(Double)
        /// No effort of its own: the athlete's median effort for that discipline in the comparison window.
        case imputed(Double)
        /// No effort and nothing to estimate it from.
        case unknown

        public var value: Double? {
            switch self {
            case let .recorded(value), let .heartRate(value), let .imputed(value): value
            case .unknown: nil
            }
        }

        public var isMeasured: Bool {
            switch self {
            case .recorded, .heartRate: true
            case .imputed, .unknown: false
            }
        }
    }

    public let day: CalendarDay
    public let discipline: TrainingDiscipline
    /// `nil` when the duration is unknown.
    public let minutes: Double?
    public let effort: Effort

    public init(day: CalendarDay, discipline: TrainingDiscipline, minutes: Double?, effort: Effort) {
        self.day = day
        self.discipline = discipline
        self.minutes = minutes
        self.effort = effort
    }

    /// `nil` when the duration or the effort is unknown.
    public var load: Double? {
        guard let minutes, let effort = effort.value else { return nil }
        return Workload.sessionRPELoad(rpe: effort, durationMinutes: minutes)
    }
}

/// One discipline's load in the last 7 days and in the usual week.
public struct WeeklyLoadPart: Hashable, Sendable {
    public let lastWeek: Double
    public let usualWeek: Double

    public init(lastWeek: Double, usualWeek: Double) {
        self.lastWeek = lastWeek
        self.usualWeek = usualWeek
    }

    /// `nil` when this discipline had no load in the usual weeks.
    public var ratio: Double? { usualWeek > 0 ? lastWeek / usualWeek : nil }
}

/// Sessions with a measured effort (rated, or from heart rate) against all sessions, for each window.
public struct WeeklyLoadCoverage: Hashable, Sendable {
    public struct Window: Hashable, Sendable {
        public let sessions: Int
        public let measured: Int

        public init(sessions: Int, measured: Int) {
            self.sessions = sessions
            self.measured = measured
        }

        /// 1 when the window has no sessions: nothing is missing.
        public var measuredShare: Double { sessions == 0 ? 1 : Double(measured) / Double(sessions) }
        public var estimated: Int { sessions - measured }
    }

    public let lastWeek: Window
    public let usualWeeks: Window

    public init(lastWeek: Window, usualWeeks: Window) {
        self.lastWeek = lastWeek
        self.usualWeeks = usualWeeks
    }

    public var isPartlyEstimated: Bool { lastWeek.estimated > 0 || usualWeeks.estimated > 0 }
}

/// The weekly comparison, or why there is none. Missing effort never reads as a light week.
public enum WeeklyLoadComparison: Hashable, Sendable {
    case available(WeeklyLoadChange)
    case unavailable(Gap)

    public enum Gap: Hashable, Sendable {
        /// No training load in the 3 weeks before the last 7 days.
        case noUsualWeek
        /// Some sessions of this discipline have no duration, or no effort and no typical effort to stand in.
        case unestimated(TrainingDiscipline)
        /// Fewer than `minimumMeasuredShare` of a window's sessions have a measured effort.
        case lowCoverage(measured: Int, sessions: Int)
        /// The run sources could not be read, so running load is unknown.
        case runsUnavailable
    }

    public var change: WeeklyLoadChange? {
        if case let .available(change) = self { change } else { nil }
    }
}

extension Workload {
    public struct CombinedLoadSettings: Hashable, Sendable {
        /// A window needs at least this share of sessions with a measured effort (heuristic).
        public var minimumMeasuredShare = 0.5
        /// Bounds of a run effort estimated from heart rate, on the CR-10 scale used for session RPE.
        public var runEffortRange = 1.0...10.0

        public init() {}
    }

    /// The effort of a run on the CR-10 scale, estimated as ten times the fraction of the heart-rate reserve its
    /// average heart rate used (the walking rule uses the same proxy). Heuristic; `nil` without usable heart rate.
    /// Average heart rate lags short hard efforts, so intervals read lower than the athlete would rate them.
    public static func runEffort(
        _ run: RunActivity, reserve: HeartRateReserve?, settings: CombinedLoadSettings = .init()
    ) -> Double? {
        guard let reserve, let heartRate = run.averageHeartRate,
              let fraction = reserve.fraction(at: heartRate) else { return nil }
        return min(settings.runEffortRange.upperBound, max(settings.runEffortRange.lowerBound, 10 * fraction))
    }

    /// Lifting sessions and runs in `range` as session loads. Runs are deduplicated across sources first; a
    /// session without its own effort takes the athlete's median measured effort for that discipline in `range`.
    public static func sessionLoads(
        strength: [StrengthSession], runs: [RunActivity], reserve: HeartRateReserve?,
        runEffortReports: [RunEffortReport] = [],
        in range: ClosedRange<CalendarDay>, calendar: Calendar = .current, settings: CombinedLoadSettings = .init()
    ) -> [SessionLoad] {
        func minutes(_ seconds: Double?) -> Double? {
            guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
            return seconds / 60
        }
        var loads: [SessionLoad] = []
        for session in strength {
            let day = CalendarDay(session.startedAt, calendar: calendar)
            guard range.contains(day) else { continue }
            loads.append(SessionLoad(
                day: day, discipline: .strength, minutes: minutes(session.durationSeconds),
                effort: strengthEffort(session).map(SessionLoad.Effort.recorded) ?? .unknown
            ))
        }
        let uniqueRuns = RunDeduplication.removingDuplicates(runs)
        let recordedEfforts = recordedRunEfforts(runEffortReports, runs: uniqueRuns)
        for (index, run) in uniqueRuns.enumerated() {
            let day = CalendarDay(run.startedAt, calendar: calendar)
            guard range.contains(day) else { continue }
            let effort = recordedEfforts[index].map(SessionLoad.Effort.recorded)
                ?? runEffort(run, reserve: reserve, settings: settings).map(SessionLoad.Effort.heartRate)
                ?? .unknown
            loads.append(SessionLoad(
                day: day, discipline: .running, minutes: minutes(run.durationSeconds), effort: effort
            ))
        }
        return imputingMissingEfforts(loads)
    }

    /// Assigns each answer once, even when two distinct runs overlap in time.
    private static func recordedRunEfforts(_ reports: [RunEffortReport], runs: [RunActivity]) -> [Int: Double] {
        var efforts: [Int: Double] = [:]
        for report in reports {
            guard let rating = report.validRPE else { continue }
            if let index = report.matchingIndex(in: runs) { efforts[index] = rating }
        }
        return efforts
    }

    /// Fills unknown efforts with the median measured effort of the same discipline, when there is one.
    static func imputingMissingEfforts(_ loads: [SessionLoad]) -> [SessionLoad] {
        var typical: [TrainingDiscipline: Double] = [:]
        for discipline in [TrainingDiscipline.strength, .running] {
            let measured = loads.filter { $0.discipline == discipline && $0.effort.isMeasured }
                .compactMap(\.effort.value).sorted()
            guard !measured.isEmpty else { continue }
            let middle = measured.count / 2
            typical[discipline] = measured.count.isMultiple(of: 2)
                ? (measured[middle - 1] + measured[middle]) / 2 : measured[middle]
        }
        return loads.map { load in
            guard load.effort == .unknown, let effort = typical[load.discipline] else { return load }
            return SessionLoad(day: load.day, discipline: load.discipline, minutes: load.minutes,
                               effort: .imputed(effort))
        }
    }

    /// The last 7 days against the usual week (days −27…−7) across lifting, running and extra walking
    /// (`weekly-load-change`). Adding lifting and running RPE-minutes is a heuristic: both are on the session-RPE
    /// scale, but no study has validated the sum for hybrid training, so the parts are kept for the explanation.
    public static func weeklyComparison(
        sessions: [SessionLoad], on day: CalendarDay, calendar: Calendar = .current,
        walking: [EverydayMovement.WalkingLoad] = [], settings: CombinedLoadSettings = .init()
    ) -> WeeklyLoadComparison {
        let lastWeekStart = day.adding(days: -6, calendar: calendar)
        let usualStart = day.adding(days: usualStartOffset, calendar: calendar)
        let inWindow = sessions.filter { (usualStart...day).contains($0.day) }
        if let missing = inWindow.first(where: { $0.load == nil }) {
            return .unavailable(.unestimated(missing.discipline))
        }
        let last = inWindow.filter { $0.day >= lastWeekStart }
        let usual = inWindow.filter { $0.day < lastWeekStart }
        let coverage = WeeklyLoadCoverage(
            lastWeek: .init(sessions: last.count, measured: last.filter(\.effort.isMeasured).count),
            usualWeeks: .init(sessions: usual.count, measured: usual.filter(\.effort.isMeasured).count)
        )
        for window in [coverage.lastWeek, coverage.usualWeeks]
        where window.measuredShare < settings.minimumMeasuredShare {
            return .unavailable(.lowCoverage(measured: window.measured, sessions: window.sessions))
        }
        var parts: [TrainingDiscipline: WeeklyLoadPart] = [:]
        for discipline in [TrainingDiscipline.strength, .running] {
            let lastLoad = last.filter { $0.discipline == discipline }.compactMap(\.load).reduce(0, +)
            let usualLoad = usual.filter { $0.discipline == discipline }.compactMap(\.load).reduce(0, +) / 3
            guard lastLoad > 0 || usualLoad > 0 else { continue }
            parts[discipline] = WeeklyLoadPart(lastWeek: lastLoad, usualWeek: usualLoad)
        }
        let dailyLoads = inWindow.compactMap { session in session.load.map { DailyLoad(day: session.day, load: $0) } }
        guard let change = weeklyLoadChange(loads: dailyLoads, on: day, calendar: calendar, walking: walking) else {
            return .unavailable(.noUsualWeek)
        }
        return .available(WeeklyLoadChange(
            lastWeek: change.lastWeek, usualWeek: change.usualWeek, walkingLastWeek: change.walkingLastWeek,
            parts: parts, coverage: coverage
        ))
    }
}
