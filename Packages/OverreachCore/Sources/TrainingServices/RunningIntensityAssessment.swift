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
    /// Recent linked threshold or interval sessions were mostly slower than their prescribed paces.
    public let hardRunsTooSlow: Bool
    public static let paceDriftEvidence = EvidenceReference(key: "running-pace-drift", level: .heuristic)

    /// Supply tracks to enable the training fallback. An empty dictionary still allows whole-lap efforts.
    public static func assess(
        goal: TrainingGoal, runs: [RunActivity], today: CalendarDay, calendar: Calendar, historyComplete: Bool = true,
        tracks: [String: RunningTrack]? = [:]
    ) -> Self {
        let schedule = goal.scheduledRuns
        // A completion-only goal gets no pace prescription.
        let estimate = goal.running?.targetSeconds == nil ? nil
            : RunningIntensity.estimate(runs: runs, schedule: schedule, today: today, calendar: calendar)
                ?? tracks.flatMap {
                    trainingEstimate(runs: runs, schedule: schedule, tracks: $0, today: today, calendar: calendar)
                }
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
                                                     calendar: calendar),
                    hardRunsTooSlow: hardRunsTooSlow(schedule, runs: runs, today: today, calendar: calendar))
    }

    private static func hardRunsTooSlow(
        _ schedule: [PlannedRun], runs: [RunActivity], today: CalendarDay, calendar: Calendar
    ) -> Bool {
        let recent = schedule.compactMap { planned -> (Date, Bool)? in
            guard planned.purpose == .threshold || planned.purpose == .intervals,
                  let completion = planned.completion, CalendarDay(completion.startedAt, calendar: calendar) <= today,
                  let prescription = planned.prescription, prescription.intensityBasis == .pace,
                  let target = prescription.intensityTarget, target > 0,
                  let pace = workPace(planned, completion: completion, runs: runs), pace.isFinite, pace > 0
            else { return nil }
            return (completion.startedAt, pace > Double(target) * 1.05)
        }.sorted { $0.0 > $1.0 }.prefix(4)
        return recent.count == 4 && recent.count { $0.1 } >= 3
    }

    private static func workPace(
        _ planned: PlannedRun, completion: PlannedRunCompletion, runs: [RunActivity]
    ) -> Double? {
        if let recorded = runs.first(where: { $0.workPaceSecondsPerKm != nil && completion.matches($0) }) {
            return recorded.workPaceSecondsPerKm
        }
        // Whole-run pace is comparable only for a steady threshold prescription.
        guard planned.purpose == .threshold, let prescription = planned.prescription,
              prescription.repetitions == nil, prescription.warmUpMinutes == nil, prescription.coolDownMinutes == nil,
              let meters = completion.distanceMeters, meters.isFinite, meters > 0
        else { return nil }
        return completion.durationSeconds / (meters / 1_000)
    }

    private static func trainingEstimate(
        runs: [RunActivity], schedule: [PlannedRun], tracks: [String: RunningTrack], today: CalendarDay,
        calendar: Calendar
    ) -> RunningIntensity.Estimate? {
        let easy = schedule.filter { $0.purpose == .easy }.compactMap(\.completion)
        let candidates = runs.filter { run in !easy.contains { $0.matches(run) } }
        let curve = RunningBestEfforts.curve(runs: candidates, tracks: tracks, today: today, calendar: calendar)
        let timed = curve.filter {
            if case .seconds = $0.span { return true }
            return false
        }
        let efforts = timed.isEmpty ? curve.filter { (180...1_800).contains($0.seconds) } : timed
        guard let shortest = efforts.min(by: { $0.seconds < $1.seconds }),
              let longest = efforts.max(by: { $0.seconds < $1.seconds }),
              // A nearly flat pace curve provides no evidence of a harder short effort.
              shortest.paceSecondsPerKm < longest.paceSecondsPerKm * (1 - RunningIntensity.Settings().noiseGap),
              let speed = CriticalSpeed.estimate(from: efforts),
              let latest = efforts.map(\.start).max() else { return nil }
        return RunningIntensity.trainingEstimate(speed, day: CalendarDay(latest, calendar: calendar))
    }

    /// At least three of the last four linked easy runs since the race were faster than the easy range. Only easy
    /// runs are read: the average pace of a session with recoveries says nothing about its work pace.
    private static func easyRunsTooFast(
        _ schedule: [PlannedRun], estimate: RunningIntensity.Estimate?, targets: [RunningIntensity.Target],
        calendar: Calendar
    ) -> Bool {
        guard let estimate, estimate.source != .training,
              let easy = targets.first(where: { $0.zone == .easy }) else { return false }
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
