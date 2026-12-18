import Analytics
import Domain
import Foundation
import PresentationKit

public struct RunningGoalPathway: Hashable, Sendable {
    public let targetDate: String?
    public let latestResult: String?
    public let comparison: String?
    public let nextAction: String
    public let nextScheduledDay: CalendarDay?

    init(
        goal: TrainingGoal, running: RunningGoal, progress: RunningGoalProgress,
        runs: [RunActivity], now: Date, calendar: Calendar, format: Format = Format()
    ) {
        let today = CalendarDay(now, calendar: calendar)
        let dateStyle = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()
        targetDate = goal.targetDate.map {
            L10n.format("Target date: {1}", $0.startDate(in: calendar).formatted(dateStyle))
        }

        let next = goal.scheduledRuns.filter {
            $0.day >= today && $0.purpose != .rest && !$0.isPostponed && $0.completion == nil
        }.map(\.day).min()
        nextScheduledDay = next
        let scheduledAction = next.map { Self.calendarAction($0, calendar: calendar, dateStyle: dateStyle) }
        if running.targetSeconds != nil {
            let results = Self.raceResults(goal: running, schedule: goal.scheduledRuns, runs: runs, through: now)
            if let latest = results.first {
                latestResult = L10n.format(
                    "Latest comparable race: {1} on {2}",
                    format.minutesAndSeconds(Int(latest.elapsedSeconds.rounded(.up))),
                    latest.run.startedAt.formatted(dateStyle)
                )
                let matching = results.filter { $0.run.source == latest.run.source }
                comparison = Self.raceComparison(matching, hasTargetDate: goal.targetDate != nil, format: format)
                nextAction = scheduledAction
                    ?? L10n.text("If you repeat this distance, record the result for comparison.")
            } else {
                latestResult = L10n.text("No comparable race result yet.")
                comparison = nil
                nextAction = L10n.text("When you have a comparable race result, record it to establish a baseline.")
            }
        } else {
            let linked = Self.measuredRuns(progress.rows, through: now)
            latestResult = linked.first.map {
                L10n.format("Latest linked run: {1} on {2}", $0.summary, $0.result.startedAt.formatted(dateStyle))
            }
            comparison = linked.count == 1
                ? L10n.text("1 linked run with distance recorded")
                : L10n.format("{1} linked runs with distance recorded", linked.count)
            nextAction = Self.completionAction(goal: running, progress: progress, scheduled: scheduledAction)
        }
    }

    private static func measuredRuns(_ rows: [RunningGoalResultRow], through now: Date) -> [RunningGoalResultRow] {
        rows.filter {
            guard let distance = $0.result.distanceMeters else { return false }
            return $0.result.startedAt <= now && distance.isFinite && distance > 0
        }.sorted { $0.result.startedAt > $1.result.startedAt }
    }

    private static func completionAction(
        goal: RunningGoal, progress: RunningGoalProgress, scheduled: String?
    ) -> String {
        if progress.rows.contains(where: \.meetsGoal) {
            return L10n.text("Your linked result is available below.")
        }
        if goal.aimsForPainFree {
            return L10n.text("Check Today for run/walk guidance based on your recent runs and check-in.")
        }
        return scheduled
            ?? L10n.text("If you record a run for this goal, link it in the calendar to see your progress.")
    }

    private static func calendarAction(
        _ day: CalendarDay, calendar: Calendar, dateStyle: Date.FormatStyle
    ) -> String {
        L10n.format("You can review your next planned run on {1}.", day.startDate(in: calendar).formatted(dateStyle))
    }

    private struct RaceResult {
        let run: RunActivity
        let elapsedSeconds: Double
    }

    private static func raceResults(
        goal: RunningGoal, schedule: [PlannedRun], runs: [RunActivity], through now: Date
    ) -> [RaceResult] {
        let linked = schedule.filter { $0.purpose == .race }.compactMap(\.completion)
        return runs.compactMap { run in
            guard run.kind == .race || linked.contains(where: { $0.matches(run) }),
                  run.startedAt <= now,
                  let seconds = RunningPerformance.wholeActivityTime(at: goal.distanceMeters, in: run),
                  seconds < 7 * 86_400 else { return nil }
            return RaceResult(run: run, elapsedSeconds: seconds)
        }.sorted { ($0.run.startedAt, $0.run.id) > ($1.run.startedAt, $1.run.id) }
    }

    private static func raceComparison(
        _ results: [RaceResult], hasTargetDate: Bool, format: Format
    ) -> String {
        guard hasTargetDate, results.count >= 2 else {
            return results.count == 1 ? L10n.text("1 comparable race from this source")
                : L10n.format("{1} comparable races from this source", results.count)
        }
        let latest = Int(results[0].elapsedSeconds.rounded(.up))
        let previous = Int(results[1].elapsedSeconds.rounded(.up))
        if latest == previous {
            return L10n.format("Latest two of {1} comparable races: same recorded time.", results.count)
        }
        let difference = format.minutesAndSeconds(abs(latest - previous))
        return latest < previous
            ? L10n.format("Latest two of {1} comparable races: {2} faster.", results.count, difference)
            : L10n.format("Latest two of {1} comparable races: {2} slower.", results.count, difference)
    }
}

extension PlanModel {
    public var runningGoalPathway: RunningGoalPathway? {
        guard let goal = profile.goal, let running = goal.running, let progress = runningGoalProgress else {
            return nil
        }
        return RunningGoalPathway(
            goal: goal, running: running, progress: progress, runs: recentRuns, now: clock(), calendar: calendar
        )
    }
}
