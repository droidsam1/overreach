import Analytics
import Domain
import Foundation
import PresentationKit

public struct RunningGoalPathway: Hashable, Sendable {
    public let targetDate: String?
    public let latestResult: String?
    public let comparison: String?
    public let raceEvidence: [String]
    public let nextAction: String
    public let nextScheduledDay: CalendarDay?
    public let offersTodayGuidance: Bool

    init(
        goal: TrainingGoal, running: RunningGoal, progress: RunningGoalProgress,
        runs: [RunActivity], now: Date, calendar: Calendar, historyComplete: Bool = true, format: Format = Format()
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
        offersTodayGuidance = running.targetSeconds == nil && running.aimsForPainFree
            && !progress.rows.contains(where: \.meetsGoal)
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
                let showsComparison = historyComplete && goal.targetDate != nil
                raceEvidence = matching.prefix(showsComparison ? 2 : 1).map {
                    $0.detail(dateStyle: dateStyle, format: format)
                }
                comparison = historyComplete
                    ? Self.raceComparison(matching, hasTargetDate: goal.targetDate != nil, format: format)
                    : L10n.text("Running history is incomplete.")
                nextAction = scheduledAction
                    ?? L10n.text("If you repeat this distance, record the result for comparison.")
            } else {
                latestResult = historyComplete ? L10n.text("No comparable race result yet.")
                    : L10n.text("Comparable race results are unavailable.")
                comparison = nil
                raceEvidence = []
                nextAction = scheduledAction
                    ?? L10n.text("When you have a comparable race result, record it to establish a baseline.")
            }
        } else {
            raceEvidence = []
            let linked = Self.measuredRuns(progress.rows, through: now)
            latestResult = linked.first.map {
                L10n.format("Latest linked run: {1} on {2}", $0.summary, $0.result.startedAt.formatted(dateStyle))
            }
            comparison = Self.linkedComparison(goal: goal, runs: runs, now: now, format: format)
                ?? Self.linkedCoverage(count: linked.count)
            nextAction = Self.completionAction(progress: progress, scheduled: scheduledAction)
        }
    }

    private static func measuredRuns(_ rows: [RunningGoalResultRow], through now: Date) -> [RunningGoalResultRow] {
        rows.filter {
            guard let distance = $0.result.distanceMeters else { return false }
            return $0.result.startedAt <= now && distance.isFinite && distance > 0
        }.sorted { $0.result.startedAt > $1.result.startedAt }
    }

    private static func completionAction(progress: RunningGoalProgress, scheduled: String?) -> String {
        if progress.rows.contains(where: \.meetsGoal) {
            return L10n.text("Your linked result is available below.")
        }
        return scheduled
            ?? L10n.text("If you record a run for this goal, link it in the calendar to see your progress.")
    }

    private struct LinkedDistance {
        let run: PlannedRunCompletion
        let purpose: PlannedRun.Purpose
        let distance: Double
    }

    private static func linkedComparison(
        goal: TrainingGoal, runs: [RunActivity], now: Date, format: Format
    ) -> String? {
        guard goal.targetDate != nil, let running = goal.running else { return nil }
        let measured = goal.scheduledRuns.compactMap { entry -> LinkedDistance? in
            guard let result = entry.completion, result.startedAt <= now,
                  !running.aimsForPainFree || (result.painDuring == false && result.painAfter == false),
                  let distance = running.requiresContinuousRunning
                    ? continuousDistance(result, runs: runs) : result.distanceMeters,
                  distance.isFinite, distance > 0 else { return nil }
            return LinkedDistance(run: result, purpose: entry.purpose, distance: distance)
        }.sorted { $0.run.startedAt > $1.run.startedAt }
        guard let latest = measured.first, let previous = measured.dropFirst().first(where: {
            $0.run.source == latest.run.source && $0.purpose == latest.purpose && !$0.run.matches(latest.run)
        }) else { return nil }
        let first = format.number(previous.distance / 1_000, maxFractionDigits: 2)
        let second = format.number(latest.distance / 1_000, maxFractionDigits: 2)
        return running.requiresContinuousRunning
            ? L10n.format("Continuous stretches in comparable linked runs: {1} km, then {2} km.", first, second)
            : L10n.format("Distances in comparable linked runs: {1} km, then {2} km.", first, second)
    }

    private static func continuousDistance(_ result: PlannedRunCompletion, runs: [RunActivity]) -> Double? {
        if let distance = result.longestContinuousRunMeters { return distance }
        if let activity = runs.first(where: { result.matches($0) }) {
            return RunWalkProgression.knownStretch(activity, outcomes: [result])
        }
        return result.declaredContinuous == true ? result.distanceMeters : nil
    }

    private static func linkedCoverage(count: Int) -> String {
        count == 1 ? L10n.text("1 linked run with distance recorded")
            : L10n.format("{1} linked runs with distance recorded", count)
    }

    private static func calendarAction(
        _ day: CalendarDay, calendar: Calendar, dateStyle: Date.FormatStyle
    ) -> String {
        L10n.format("You can review your next planned run on {1}.", day.startDate(in: calendar).formatted(dateStyle))
    }

    private struct RaceResult {
        let run: RunActivity
        let elapsedSeconds: Double

        func detail(dateStyle: Date.FormatStyle, format: Format) -> String {
            L10n.format(
                "Race on {1}: {2} · {3}", run.startedAt.formatted(dateStyle),
                format.minutesAndSeconds(Int(elapsedSeconds.rounded(.up))), run.source.displayName
            )
        }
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
            goal: goal, running: running, progress: progress, runs: recentRuns, now: clock(), calendar: calendar,
            historyComplete: recentRunHistoryComplete
        )
    }
}
