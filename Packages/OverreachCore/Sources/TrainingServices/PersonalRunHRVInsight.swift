import Analytics
import Domain
import Foundation

extension TrainingRecordLoader.Snapshot {
    /// Local recovery insight. Context export and training decisions do not consume it.
    public func personalRunHRVResponse(
        profile: AthleteProfile?, runResolution: RunMatchResolution, today: CalendarDay,
        calendar: Calendar = .current
    ) -> PersonalRunHRVResponse.Finding? {
        guard let profile, !profile.usesCyclePhase, !sessionsFailed, !record.runReadFailed, !checkInHistoryFailed,
              !metrics.failedSources.contains(.garmin) else { return nil }

        let originals = Dictionary(
            runOriginals.filter { $0.source == .garmin }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let runs = runResolution.activities(for: .derivedContribution).map { run in
            run.source == .garmin ? originals[run.id] ?? run : run
        }
        var blocked: Set<CalendarDay> = []
        let start = today.adding(days: -PersonalRunHRVResponse.windowDays, calendar: calendar)

        func blockDays(from date: Date, through end: Date) {
            var day = max(start, CalendarDay(date, calendar: calendar))
            let last = min(today, CalendarDay(max(date, end), calendar: calendar))
            while day <= last {
                blocked.insert(day)
                day = day.adding(days: 1, calendar: calendar)
            }
        }

        for session in record.sessions {
            blockDays(from: session.startedAt, through: session.endedAt ?? session.startedAt)
        }
        for activity in strengthOriginals {
            let end = activity.durationSeconds.isFinite ? activity.endedAt : activity.startedAt
            blockDays(from: activity.startedAt, through: end)
        }
        for run in runResolution.runs.map(\.activity) {
            let elapsed = run.elapsedSeconds ?? run.durationSeconds
            guard elapsed.isFinite, elapsed > 0 else { continue }
            let end = run.startedAt.addingTimeInterval(elapsed)
            if CalendarDay(end, calendar: calendar) != CalendarDay(run.startedAt, calendar: calendar) {
                blockDays(from: run.startedAt, through: end)
            }
        }
        for candidate in runResolution.candidates where !candidate.isSeparate {
            blocked.insert(CalendarDay(candidate.garmin.startedAt, calendar: calendar))
            blocked.insert(CalendarDay(candidate.appleHealth.startedAt, calendar: calendar))
        }
        return PersonalRunHRVResponse.assess(
            before: today, history: .init(
                runs: runs, blockedDays: blocked, metrics: metricsBySource, checkIns: allCheckIns
            ),
            maximumHeartRate: profile.maxHeartRate, calendar: calendar
        )
    }
}
