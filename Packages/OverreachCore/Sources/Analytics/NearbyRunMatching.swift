import Domain
import Foundation

/// A conservative match for ordinary easy runs. A nearby run can satisfy at most one plan entry.
public enum NearbyRunMatching {
    public static func acceptsDate(
        _ startedAt: Date, for day: CalendarDay, purpose: PlannedRun.Purpose, calendar: Calendar
    ) -> Bool {
        let recorded = CalendarDay(startedAt, calendar: calendar)
        return recorded == day || (purpose == .easy
            && (day.adding(days: -1, calendar: calendar)...day.adding(days: 1, calendar: calendar)).contains(recorded))
    }

    public struct Candidate: Sendable {
        public let entry: PlannedRun
        public let activity: RunActivity

        public var completion: PlannedRunCompletion { PlannedRunCompletion(activity) }
    }

    public struct Matches: Sendable {
        public var automatic: [UUID: PlannedRunCompletion] = [:]
        public var suggested: [Candidate] = []
    }

    public static func find(
        schedule: [PlannedRun], runs: [RunActivity], now: Date, calendar: Calendar
    ) -> Matches {
        let today = CalendarDay(now, calendar: calendar)
        let oldest = today.adding(days: -1, calendar: calendar).startDate(in: calendar)
        let linked = schedule.compactMap(\.completion)
        let pending = schedule.filter { $0.completion == nil && !$0.isPostponed && $0.purpose != .rest }
        let completed = runs.filter { run in
            run.startedAt >= oldest && run.durationSeconds.isFinite && run.durationSeconds > 0
                && run.startedAt.addingTimeInterval(run.durationSeconds) <= now
                && run.kind != .race && run.isTimeTrial != true
                && !linked.contains { $0.matches(run) }
        }
        let byActivity = completed.map { run in
            (run, pending.filter { entry in
                acceptsDate(run.startedAt, for: entry.day, purpose: entry.purpose, calendar: calendar)
                    && (entry.day == CalendarDay(run.startedAt, calendar: calendar) || fits(run, entry))
            })
        }
        let counts = byActivity.reduce(into: [UUID: Int]()) { counts, match in
            for entry in match.1 { counts[entry.id, default: 0] += 1 }
        }
        var result = Matches()
        for (run, entries) in byActivity {
            for entry in entries where isCompatible(run, with: entry, calendar: calendar) {
                let candidate = Candidate(entry: entry, activity: run)
                if entries.count == 1, counts[entry.id] == 1 {
                    result.automatic[entry.id] = candidate.completion
                } else {
                    result.suggested.append(candidate)
                }
            }
        }
        return result
    }

    public static func isCompatible(_ run: RunActivity, with entry: PlannedRun, calendar: Calendar) -> Bool {
        entry.purpose == .easy && !entry.isPostponed && entry.completion == nil && entry.skipsAutomaticLink != true
            && acceptsDate(run.startedAt, for: entry.day, purpose: entry.purpose, calendar: calendar)
            && fits(run, entry)
    }

    private static func fits(_ run: RunActivity, _ entry: PlannedRun) -> Bool {
        let minutes = entry.durationMinutes.flatMap { $0 > 0 ? $0 : nil }
        let meters = entry.distanceMeters.flatMap { $0 > 0 ? $0 : nil }
        guard minutes != nil || meters != nil else { return false }
        // Allow a quarter of the target in either direction, including warm-up and cool-down.
        return (minutes.map { withinTolerance(run.durationSeconds, target: Double($0) * 60) } ?? true)
            && (meters.map { withinTolerance(run.distanceMeters, target: Double($0)) } ?? true)
    }

    private static func withinTolerance(_ actual: Double, target: Double) -> Bool {
        actual.isFinite && abs(actual - target) <= target * 0.25
    }
}
