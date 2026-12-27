import Analytics
import Domain

extension PlanProjection {
    /// Compare only prescriptions whose continuous distance is explicit. Intervals can include walking or standing.
    var continuousRunReview: [PlanEvaluation.Diagnostic] {
        let continuous = pendingRuns.filter {
            $0.purpose != .intervals && $0.distanceMeters.map { $0 > 0 } == true
                && ($0.prescription?.repetitions ?? 0) <= 1
                && ($0.prescription?.warmUpMinutes ?? 0) == 0
                && ($0.prescription?.coolDownMinutes ?? 0) == 0
        }
        guard !continuous.isEmpty else { return [] }
        guard let known = history.value?.longestKnownContinuousMeters else {
            return [.init("continuousRunUnavailable", "schedule",
                          "Continuous running check unavailable. Record run/walk splits or confirm a continuous run.")]
        }
        let limit = max(known + Double(RunWalkProgression.Settings().segmentStepMeters), nextContinuousStretch ?? 0)
        return continuous.compactMap { run in
            guard let distance = run.distanceMeters, Double(distance) > limit else { return nil }
            return .init("continuousRunIncrease", "schedule[\(run.day)]",
                         "The continuous run of \(distance) m exceeds the recent known stretch of \(Int(known)) m "
                             + "by more than the progression allows. "
                             + "Shorten the stretch or add walk breaks.",
                         evidence: .init(key: "continuous-run-plan-step", level: .heuristic))
        }
    }
    /// The progression can remove the last walk break when the session ceiling is close.
    private var nextContinuousStretch: Double? {
        guard let runs = history.runs, let runningGoal = goal?.running, runningGoal.aimsForPainFree else { return nil }
        let outcomes = snapshot.profile?.goal?.scheduledRuns.compactMap(\.completion) ?? []

        let now = snapshot.today.startDate(in: snapshot.calendar).addingTimeInterval(-1)
        guard let advice = RunWalkProgression.advise(
            goal: runningGoal,
            runs: runs.map { run in
                guard let part = run.runWalk?.running, part.segments != 1,
                      part.longestSegmentMeters == nil else { return run }
                var withoutUnprovenStretch = run
                withoutUnprovenStretch.runWalk?.running = nil
                return withoutUnprovenStretch
            }, outcomes: outcomes, painReports: goal?.runPainReports ?? [],
            now: now, calendar: snapshot.calendar
        ),
              advice.phase == .progress else { return nil }
        let stretch = advice.blocks.compactMap { block -> Double? in
            if case let .run(meters) = block { return Double(meters) }
            return nil
        }.max()
        guard let stretch, let known = history.value?.longestKnownContinuousMeters,
              stretch <= known + Double(2 * RunWalkProgression.Settings().segmentStepMeters) else { return nil }
        return stretch
    }
}
