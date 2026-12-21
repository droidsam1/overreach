import Domain
import Foundation

/// Match easy runs and structured intervals. A nearby run can satisfy at most one plan entry.
public enum NearbyRunMatching {
    public static func acceptsDate(
        _ startedAt: Date, for day: CalendarDay, purpose: PlannedRun.Purpose, calendar: Calendar
    ) -> Bool {
        let recorded = CalendarDay(startedAt, calendar: calendar)
        if recorded == day { return true }
        if recorded > day { return purpose == .easy && recorded == day.adding(days: 1, calendar: calendar) }
        return (purpose == .easy || purpose == .intervals) && recorded >= day.adding(days: -2, calendar: calendar)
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
        let restDays = Set(schedule.filter { $0.purpose == .rest }.map(\.day))
        let completed = runs.filter { run in
            run.startedAt >= oldest && run.durationSeconds.isFinite && run.durationSeconds > 0
                && run.startedAt.addingTimeInterval(run.durationSeconds) <= now
                && !restDays.contains(CalendarDay(run.startedAt, calendar: calendar))
                && run.kind != .race && run.isTimeTrial != true
                && !linked.contains { $0.matches(run) }
        }
        let byActivity = completed.map { run in
            let recorded = CalendarDay(run.startedAt, calendar: calendar)
            let entries = pending.filter { entry in
                acceptsDate(run.startedAt, for: entry.day, purpose: entry.purpose, calendar: calendar)
                    && (entry.day == recorded || (fits(run, entry)
                        && (entry.purpose != .intervals || matchesStructure(run, entry))))
            }
            return (run, preferred(entries, for: run, calendar: calendar))
        }
        let counts = byActivity.reduce(into: [UUID: Int]()) { counts, match in
            for entry in match.1 { counts[entry.id, default: 0] += 1 }
        }
        var result = Matches()
        for (run, entries) in byActivity {
            for entry in entries where isCompatible(run, with: entry, calendar: calendar) {
                let candidate = Candidate(entry: entry, activity: run)
                if entries.count == 1, counts[entry.id] == 1 {
                    // Count all alternatives before applying the late-sync cut-off.
                    guard entry.day <= today || CalendarDay(run.startedAt, calendar: calendar) == today else {
                        result.suggested.append(candidate)
                        continue
                    }
                    result.automatic[entry.id] = candidate.completion
                } else {
                    result.suggested.append(candidate)
                }
            }
        }
        return result
    }

    public static func isCompatible(_ run: RunActivity, with entry: PlannedRun, calendar: Calendar) -> Bool {
        (entry.purpose == .easy || (entry.purpose == .intervals && matchesStructure(run, entry)))
            && !entry.isPostponed && entry.completion == nil && entry.skipsAutomaticLink != true
            && acceptsDate(run.startedAt, for: entry.day, purpose: entry.purpose, calendar: calendar)
            && fits(run, entry)
    }

    private static func preferred(
        _ entries: [PlannedRun], for run: RunActivity, calendar: Calendar
    ) -> [PlannedRun] {
        let day = CalendarDay(run.startedAt, calendar: calendar)
        let sameDay = entries.filter { $0.day == day }
        if !sameDay.isEmpty {
            // Moving a compatible workout onto the recording date resolves nearby alternatives.
            if sameDay.count == 1, let entry = sameDay.first, entry.originalDay != nil,
               isCompatible(run, with: entry, calendar: calendar) { return sameDay }
            return entries
        }
        guard entries.count > 1, entries.allSatisfy({ $0.prescription?.recovery == .walk }) else {
            return entries
        }
        let structured = entries.filter { matchesStructure(run, $0) }
        return structured.count == 1 ? structured : entries
    }

    /// When lap detail is absent, use time in motion for run/walk sessions. Pauses can make elapsed
    /// time fit two adjacent prescriptions. Require a tighter (10%) fit to resolve that ambiguity.
    private static func matchesStructure(_ run: RunActivity, _ entry: PlannedRun) -> Bool {
        guard let plan = entry.prescription, let reps = plan.repetitions, reps > 0 else { return false }
        if let laps = run.laps, !laps.isEmpty {
            guard reps <= laps.count, plan.workSeconds != nil || plan.workMeters != nil else { return false }
            return laps.indices.contains { start in
                guard (laps.count - start + 1) / 2 >= reps else { return false }
                for index in 0..<reps {
                    let position = start + index * 2
                    guard matches(laps[position], seconds: plan.workSeconds, meters: plan.workMeters) else {
                        return false
                    }
                    if index + 1 < reps,
                       !matches(laps[position + 1], seconds: plan.recoverySeconds, meters: plan.recoveryMeters) {
                        return false
                    }
                }
                return true
            }
        }
        guard plan.recovery == .walk, let work = plan.workSeconds, let recovery = plan.recoverySeconds,
              let running = run.runWalk?.running, let walking = run.runWalk?.walking,
              running.segments >= reps, walking.segments >= reps - 1,
              running.durationSeconds >= Double(work) * Double(reps) * 0.75,
              walking.durationSeconds >= Double(recovery) * Double(reps - 1) * 0.75,
              let minutes = entry.durationMinutes else { return false }
        let moving = run.movingDurationSeconds ?? (running.durationSeconds + walking.durationSeconds)
        let target = Double(minutes) * 60
        return abs(moving - target) <= target * 0.1
    }

    private static func matches(_ lap: RunLap, seconds: Int?, meters: Int?) -> Bool {
        if let seconds { return withinTolerance(lap.durationSeconds, target: Double(seconds)) }
        if let meters { return withinTolerance(lap.distanceMeters, target: Double(meters)) }
        return false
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
