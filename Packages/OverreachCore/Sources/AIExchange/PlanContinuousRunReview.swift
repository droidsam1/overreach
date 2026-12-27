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
        guard let known = toleratedKnownStretch else {
            return [.init("continuousRunUnavailable", "schedule",
                          "Continuous running check unavailable. Record run/walk splits or confirm a continuous run.")]
        }
        let settings = RunWalkProgression.Settings()
        let latest = recentRunsForReview.last
        let today = snapshot.today.startDate(in: snapshot.calendar)
        let gap = latest.map {
            snapshot.calendar.dateComponents([.day], from: snapshot.calendar.startOfDay(for: $0.startedAt),
                                             to: today).day ?? 0
        } ?? settings.gapDays + 1
        let canProgress = latest.map { !isPainful($0) } == true && gap <= settings.gapDays
        let step = canProgress ? Double(settings.segmentStepMeters) : 0
        let limit = max(known + step, nextContinuousStretch ?? 0)
        return continuous.compactMap { run in
            guard let distance = run.distanceMeters, Double(distance) > limit else { return nil }
            return .init("continuousRunIncrease", "schedule[\(run.day)]",
                         "The continuous run of \(distance) m exceeds the recent known stretch of \(Int(known)) m "
                             + "by more than the progression allows. "
                             + "Shorten the stretch or add walk breaks.",
                         evidence: .init(key: "continuous-run-plan-step", level: .heuristic))
        }
    }
    private var recentRunsForReview: [RunActivity] {
        let start = snapshot.today.adding(days: -28, calendar: snapshot.calendar).startDate(in: snapshot.calendar)
        let end = snapshot.today.startDate(in: snapshot.calendar)
        return (history.runs ?? []).filter { $0.startedAt >= start && $0.startedAt < end }
            .sorted { $0.startedAt < $1.startedAt }
    }

    private func isPainful(_ run: RunActivity) -> Bool {
        let goal = snapshot.profile?.goal
        let linked = goal?.scheduledRuns.compactMap(\.completion).map(\.painReport) ?? []
        let reports = (goal?.runPainReports ?? []) + linked
        return reports.contains { $0.matches(run) && !$0.isTolerated() }
    }

    private var toleratedKnownStretch: Double? {
        let outcomes = snapshot.profile?.goal?.scheduledRuns.compactMap(\.completion) ?? []
        return recentRunsForReview.filter { !isPainful($0) }
            .compactMap { PlanEvaluationHistory.knownStretch($0, outcomes: outcomes) }
            .filter { $0.isFinite && $0 > 0 }.max()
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
        guard let stretch, let known = toleratedKnownStretch,
              stretch <= known + Double(2 * RunWalkProgression.Settings().segmentStepMeters) else { return nil }
        return stretch
    }
}
