import Domain
import Foundation

/// A cautious, athlete-relative description of reported effort on repeat easy runs (heuristic; ADR-0068).
public enum EasyRunEffortComparison {
    public static let evidence = EvidenceReference(key: "easy-run-effort-comparison", level: .heuristic)

    public struct Settings: Sendable {
        public var referenceDays = 42
        public var recentDays = 14
        public var minimumReferenceCount = 4
        public var minimumRecentCount = 2
        public var increase = 2.0
        public var treadmillGradeTolerance = 0.5
        public init() {}
    }

    public struct Result: Sendable, Equatable {
        public let protocolName: String
        public let reference: [Observation]
        public let recent: [Observation]
        public let referenceMedian: Double
        public let recentMedian: Double
        public let referenceDateRange: ClosedRange<CalendarDay>
        public let recentDateRange: ClosedRange<CalendarDay>
    }

    public struct Observation: Sendable, Equatable {
        public let day: CalendarDay
        public let rpe: Double
        public init(day: CalendarDay, rpe: Double) { self.day = day; self.rpe = rpe }
    }

    private struct ConfirmedRun {
        let activity: RunActivity
        let report: RunEffortReport
        let observation: Observation
    }

    /// Only confirmed easy protocol ratings from unique continuous runs count. Missing route/weather details remain
    /// visible as limited condition coverage and cannot be inferred from matching activity names or pace.
    public static func assess(
        runs: [RunActivity], reports: [RunEffortReport], today: CalendarDay, calendar: Calendar,
        settings: Settings = .init()
    ) -> Result? {
        let unique = RunDeduplication.removingDuplicates(runs)
        var observations: [ConfirmedRun] = []
        for run in unique {
            guard run.kind != .race, run.isTimeTrial != true,
                  run.startedAt <= today.startDate(in: calendar).addingTimeInterval(86_399),
                  run.durationSeconds.isFinite, run.durationSeconds >= 10 * 60,
                  run.distanceMeters.isFinite, run.distanceMeters >= 1_000,
                  run.runWalk?.walking == nil, run.runWalk?.standing == nil,
                  let report = reports.first(where: { $0.matches(run) }),
                  let rating = report.validRPE, let name = report.easyRunProtocol,
                  report.conditionsComparable == true, report.progressionComparable == true else { continue }
            let observation = Observation(day: CalendarDay(run.startedAt, calendar: calendar), rpe: rating)
            observations.append(ConfirmedRun(activity: run, report: report, observation: observation))
        }
        guard let latest = observations.max(by: { $0.activity.startedAt < $1.activity.startedAt }),
              let name = latest.report.easyRunProtocol else { return nil }
        guard latest.observation.day >= today.adding(days: -settings.recentDays + 1, calendar: calendar) else {
            return nil
        }
        // Races and time trials are excluded even if an old report carries the same protocol label.
        guard latest.activity.kind != .race, latest.activity.isTimeTrial != true else { return nil }
        let recentStart = today.adding(days: -settings.recentDays + 1, calendar: calendar)
        let referenceStart = today.adding(days: -settings.referenceDays, calendar: calendar)
        let sameProtocol = observations.filter { item in
            guard item.report.easyRunProtocol == name else { return false }
            guard isComparable(item.activity, with: latest.activity, tolerance: settings.treadmillGradeTolerance) else {
                return false
            }
            return true
        }
        let recent = sameProtocol.map(\.observation).filter { $0.day >= recentStart && $0.day <= today }
        let reference = sameProtocol.map(\.observation).filter { $0.day >= referenceStart && $0.day < recentStart }
        guard reference.count >= settings.minimumReferenceCount, recent.count >= settings.minimumRecentCount else {
            return nil
        }
        let referenceMedian = median(reference.map(\.rpe))
        let recentMedian = median(recent.map(\.rpe))
        guard recentMedian - referenceMedian >= settings.increase else { return nil }
        guard let referenceFirst = reference.map(\.day).min(), let referenceLast = reference.map(\.day).max(),
              let recentFirst = recent.map(\.day).min(), let recentLast = recent.map(\.day).max() else { return nil }
        return Result(protocolName: name, reference: reference.sorted { $0.day < $1.day },
                      recent: recent.sorted { $0.day < $1.day }, referenceMedian: referenceMedian,
                      recentMedian: recentMedian, referenceDateRange: referenceFirst...referenceLast,
                      recentDateRange: recentFirst...recentLast)
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    private static func isComparable(_ lhs: RunActivity, with rhs: RunActivity, tolerance: Double) -> Bool {
        guard lhs.kind == rhs.kind, lhs.durationSeconds > 0, rhs.durationSeconds > 0,
              lhs.distanceMeters > 0, rhs.distanceMeters > 0 else { return false }
        let durationRatio = lhs.durationSeconds / rhs.durationSeconds
        let distanceRatio = lhs.distanceMeters / rhs.distanceMeters
        guard (0.75...1.33).contains(durationRatio), (0.75...1.33).contains(distanceRatio) else { return false }
        let lhsGrade = averageGrade(lhs)
        let rhsGrade = averageGrade(rhs)
        guard (lhsGrade == nil) == (rhsGrade == nil) else { return false }
        guard let lhsGrade, let rhsGrade else { return true }
        return abs(lhsGrade - rhsGrade) <= tolerance
    }

    private static func averageGrade(_ run: RunActivity) -> Double? {
        guard let laps = run.laps, !laps.isEmpty,
              laps.allSatisfy({ $0.elevationGainMeters?.isFinite == true && $0.distanceMeters > 0 }) else { return nil }
        let distance = laps.reduce(0) { $0 + $1.distanceMeters }
        guard distance > 0 else { return nil }
        let gain = laps.compactMap(\.elevationGainMeters).reduce(0, +)
        return gain / distance * 100
    }
}
