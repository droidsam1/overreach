import Analytics
import Domain
import Foundation

/// One answer about running intensity for Plan and the AI plan evaluation (ADR-0035, ADR-0061).
public struct RunningIntensityAssessment: Sendable, Equatable {
    public let estimate: RunningIntensity.Estimate?
    public let targets: [RunningIntensity.Target]
    public let realism: RunningIntensity.Realism?
    public let findings: [RunningPlanReview.Finding]
    /// Recent linked easy runs were mostly faster than the easy range.
    public let easyRunsTooFast: Bool

    public static func assess(
        goal: TrainingGoal, runs: [RunActivity], today: CalendarDay, calendar: Calendar, historyComplete: Bool = true
    ) -> Self {
        let schedule = goal.scheduledRuns
        // A completion-only goal gets no pace prescription.
        let estimate = goal.running?.targetSeconds == nil ? nil
            : RunningIntensity.estimate(runs: runs, schedule: schedule, today: today, calendar: calendar)
        let targets = estimate.map { RunningIntensity.targets(for: $0, goal: goal.running) } ?? []
        let realism = estimate.flatMap { estimate in
            goal.running.flatMap {
                RunningIntensity.realism(goal: $0, estimate: estimate, targetDate: goal.targetDate,
                                         today: today, calendar: calendar)
            }
        }
        let findings = RunningPlanReview.findings(
            schedule: schedule, targetDate: goal.running?.targetSeconds == nil ? nil : goal.targetDate,
            today: today, calendar: calendar, runs: runs, historyComplete: historyComplete
        )
        return Self(estimate: estimate, targets: targets, realism: realism, findings: findings,
                    easyRunsTooFast: easyRunsTooFast(schedule, estimate: estimate, targets: targets,
                                                     calendar: calendar))
    }

    /// At least three of the last four linked easy runs since the race were faster than the easy range. Only easy
    /// runs are read: the average pace of a session with recoveries says nothing about its work pace.
    private static func easyRunsTooFast(
        _ schedule: [PlannedRun], estimate: RunningIntensity.Estimate?, targets: [RunningIntensity.Target],
        calendar: Calendar
    ) -> Bool {
        guard let estimate, let easy = targets.first(where: { $0.zone == .easy }) else { return false }
        let paces = schedule.filter { $0.purpose == .easy }.compactMap(\.completion)
            .filter { CalendarDay($0.startedAt, calendar: calendar) > estimate.day }
            .sorted { $0.startedAt > $1.startedAt }
            .compactMap { result -> Double? in
                guard let meters = result.distanceMeters, meters > 0, result.durationSeconds > 0 else { return nil }
                return result.durationSeconds / meters * 1_000
            }
            .prefix(4)
        return paces.count == 4 && paces.count { $0 < easy.paceSecondsPerKm.lowerBound } >= 3
    }
}
