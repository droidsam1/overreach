import Analytics
import Domain
import PresentationKit

struct RunningEfficiencyReading {
    let runs: [RunActivity]
    let line: ExplainedLine?
}

extension PlanModel {
    public var runningEfficiencyRuns: [RunActivity] {
        guard showsRunningCalendar, let goal = profile.goal else { return [] }
        return RunningEfficiencyTrend.eligibleRuns(
            recentRuns.map { $0.applying(profile.timeTrialRuns ?? []) }, schedule: goal.scheduledRuns,
            today: CalendarDay(clock(), calendar: calendar), calendar: calendar
        )
    }

    public var runningEfficiencyLine: ExplainedLine? {
        guard let efficiencyReading, efficiencyReading.runs == runningEfficiencyRuns else { return nil }
        return efficiencyReading.line
    }

    public var runningEfficiencyDisclaimer: String? {
        runningEfficiencyLine == nil ? nil : HealthAdviceText.disclaimer
    }

    public func loadRunningEfficiency() async {
        let runs = runningEfficiencyRuns
        guard efficiencyReading?.runs != runs,
              RunningEfficiencyTrend.direction(for: runs, calendar: calendar) != nil else { return }
        var temperatures: [RunActivity: Double] = [:]
        var environments: [RunActivity: RunEnvironmentalAssessment] = [:]
        for run in runs {
            if Task.isCancelled { return }
            temperatures[run] = await runTemperature(run)
            if let assessment = await runEnvironmentalAssessment(run) { environments[run] = assessment }
        }
        guard !Task.isCancelled, runs == runningEfficiencyRuns else { return }
        let direction = RunningEfficiencyTrend.direction(
            for: runs, temperatures: temperatures, environmentalAssessments: environments, calendar: calendar
        )
        efficiencyReading = RunningEfficiencyReading(runs: runs, line: direction.map { Self.efficiencyLine($0) })
    }

    private static func efficiencyLine(_ direction: RunningEfficiencyTrend.Direction) -> ExplainedLine {
        let summary = switch direction {
        case .improving:
            L10n.text("Recent easy runs were faster at a similar or lower heart rate, or had a lower heart rate "
                + "at a similar pace.")
        case .steady: L10n.text("Pace and average heart rate were similar across comparable easy runs.")
        case .declining:
            L10n.text("Recent easy runs were slower at a similar or higher heart rate, or had a higher heart rate "
                + "at a similar pace.")
        case .mixed: L10n.text("Pace and average heart rate changed together, so the trend is unclear.")
        }
        let caveat = L10n.text("Heat, hills and fatigue can affect pace and heart rate.")
        return ExplainedLine(text: summary + " " + caveat, evidence: RunningEfficiencyTrend.evidence)
    }
}
