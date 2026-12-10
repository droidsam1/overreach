import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// Training paces with their basis, goal realism and checks on the planned runs (ADR-0061). Nothing here changes
/// the plan.
public struct RunningIntensityNotice: Hashable, Sendable {
    /// Where the paces come from, or why there are none.
    public let basis: ExplainedLine
    public let targets: [ExplainedLine]
    /// Goal realism and checks on recently completed runs.
    public let notes: [ExplainedLine]
    public let findings: [ExplainedLine]
    /// A 12-minute test, offered only while there is no race or time trial in the window (ADR-0062).
    public let timeTrialOffer: TimeTrialOffer?
    /// The paces come from a run the athlete marked, so the mark can be taken back.
    public let canUnmarkTimeTrial: Bool

    /// - Parameters:
    ///   - isTimeGoal: completion goals get plan checks only, so `basis` explains the missing paces.
    ///   - timeTrialCandidates: recent runs that could be marked as a time trial.
    init(
        _ assessment: RunningIntensityAssessment, isTimeGoal: Bool, timeTrialCandidates: [RunActivity] = [],
        calendar: Calendar, format: Format = .init()
    ) {
        let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated)
        let date = { (day: CalendarDay) in day.startDate(in: calendar).formatted(style) }
        basis = Self.basis(assessment.estimate, isTimeGoal: isTimeGoal, date: date, format: format)
        targets = assessment.estimate == nil
            ? Self.effortGuide()
            : assessment.targets.map { Self.line($0, format: format) }
        let training = assessment.estimate?.source == .training
        var notes: [ExplainedLine] = []
        if training {
            notes.append(ExplainedLine(
                text: L10n.text("A hard race or an all-out time trial gives better training paces."),
                evidence: CriticalSpeed.evidence
            ))
        }
        if let realism = assessment.realism {
            notes.append(ExplainedLine(
                text: training ? L10n.text("Your goal time is within what your recent efforts already support.")
                    : Self.text(realism),
                evidence: training ? CriticalSpeed.evidence : RunningIntensity.zoneEvidence
            ))
        }
        if assessment.easyRunsTooFast {
            notes.append(ExplainedLine(
                text: L10n.text("Most of your last four easy runs were faster than the easy range. Slow down, "
                    + "or race again if your fitness has moved on."),
                evidence: RunningIntensity.zoneEvidence
            ))
        }
        if assessment.hardRunsTooSlow {
            notes.append(ExplainedLine(
                text: L10n.text("Most of your last four comparable threshold or interval runs were slower than "
                    + "prescribed. Consider rechecking your training paces."),
                evidence: RunningIntensityAssessment.paceDriftEvidence
            ))
        }
        self.notes = notes
        canUnmarkTimeTrial = assessment.estimate?.isTimeTrial == true
        timeTrialOffer = isTimeGoal && (assessment.estimate == nil || training)
            ? TimeTrialOffer(candidates: timeTrialCandidates, calendar: calendar, date: date, format: format) : nil
        findings = assessment.findings.map { finding in
            ExplainedLine(text: Self.text(finding, date: date, format: format), evidence: finding.evidence)
        }
    }

    private static func basis(
        _ estimate: RunningIntensity.Estimate?, isTimeGoal: Bool, date: (CalendarDay) -> String, format: Format
    ) -> ExplainedLine {
        let text: String
        if estimate?.source == .training {
            return ExplainedLine(
                text: L10n.text("Estimated from your best recent efforts; at least this fast."),
                evidence: CriticalSpeed.evidence
            )
        }
        if let estimate {
            let kilometres = format.number(estimate.distanceMeters / 1_000, maxFractionDigits: 1)
            let time = format.minutesAndSeconds(Int(estimate.seconds.rounded()))
            let recent = estimate.confidence == .recentRace
            text = switch (estimate.isTimeTrial, recent) {
            case (false, true):
                L10n.format("From your race on {1}: {2} km in {3}.", date(estimate.day), kilometres, time)
            case (false, false):
                L10n.format("From an older race, {1}: {2} km in {3}. Treat these paces with caution.",
                            date(estimate.day), kilometres, time)
            case (true, true):
                L10n.format("From your time trial on {1}: {2} km in {3}.", date(estimate.day), kilometres, time)
            case (true, false):
                L10n.format("From an older time trial, {1}: {2} km in {3}. Treat these paces with caution.",
                            date(estimate.day), kilometres, time)
            }
        } else if isTimeGoal {
            text = L10n.text("No race in the last 12 weeks, so there are no paces yet. Train by effort. Link a "
                + "race or an all-out time trial as a planned race to get paces.")
        } else {
            text = L10n.text("Your goal has no target time, so train by effort.")
        }
        return ExplainedLine(text: text, evidence: estimate?.isTimeTrial == true
            ? RunningIntensity.timeTrialEvidence : RunningIntensity.fitnessEvidence)
    }

    private static func effortGuide() -> [ExplainedLine] {
        [
            L10n.text("Easy: you can talk in full sentences."),
            L10n.text("Threshold: you can say short phrases."),
            L10n.text("Intervals: only a few words at a time."),
        ].map { ExplainedLine(text: $0, evidence: RunningIntensity.zoneEvidence) }
    }

    private static func line(_ target: RunningIntensity.Target, format: Format) -> ExplainedLine {
        let pace = { (seconds: Double) in format.minutesAndSeconds(Int(seconds.rounded())) }
        let range = pace(target.paceSecondsPerKm.lowerBound) + "–" + pace(target.paceSecondsPerKm.upperBound)
        let text = switch target.zone {
        case .easy: L10n.format("Easy: {1} /km", range)
        case .threshold: L10n.format("Threshold: {1} /km", range)
        case .interval: L10n.format("Intervals: {1} /km", range)
        case .goal: L10n.format("Goal pace: {1} /km", pace(target.paceSecondsPerKm.lowerBound))
        }
        return ExplainedLine(text: text, evidence: RunningIntensity.zoneEvidence)
    }

    private static func text(_ realism: RunningIntensity.Realism) -> String {
        switch realism {
        case .withinCurrent: L10n.text("Your goal time is within what your race suggests today.")
        case .plausible: L10n.text("Your goal time is a little faster than your race suggests today.")
        case .ambitious: L10n.text("Your goal is ambitious for your current fitness and the time left.")
        case .farBeyond:
            L10n.text("Your goal is far beyond your current estimate. Consider a later date or a slower time.")
        }
    }

    private static func text(
        _ finding: RunningPlanReview.Finding, date: (CalendarDay) -> String, format: Format
    ) -> String {
        let percent = { (fraction: Double) in
            fraction.formatted(.percent.precision(.fractionLength(0)).locale(format.locale))
        }
        return switch finding {
        case let .manyHardSessions(week, count):
            L10n.format("Week of {1}: {2} hard runs. Most weeks work with two or fewer.", date(week), count)
        case let .hardShare(week, fraction):
            L10n.format("Week of {1}: {2} of your running time is hard. Keep most of it easy.",
                        date(week), percent(fraction))
        case let .longRunShare(week, fraction):
            L10n.format("Week of {1}: the long run is {2} of your running time.", date(week), percent(fraction))
        case let .longRunLength(week, minutes):
            L10n.format("Week of {1}: a {2}-minute long run. Coaching guides usually cap long runs at about "
                + "150 minutes.", date(week), minutes)
        case let .weeklyIncrease(week, fraction):
            L10n.format("Week of {1}: {2} more running time than the week before.", date(week), percent(fraction))
        case let .missingTaper(race):
            L10n.format("Race on {1}: the week before barely cuts running. Consider less volume at the same paces.",
                        date(race))
        case let .missingDurations(week):
            L10n.format("Week of {1}: add durations to every run to check this week.", date(week))
        }
    }
}

extension PlanModel {
    /// Nil without a running goal.
    public var runningIntensity: RunningIntensityNotice? {
        guard showsRunningCalendar, let goal = profile.goal, let running = goal.running else { return nil }
        let today = CalendarDay(clock(), calendar: calendar)
        let runs = recentRuns.map { $0.applying(profile.timeTrialRuns ?? []) }
        let assessment = RunningIntensityAssessment.assess(
            goal: goal, runs: runs, today: today, calendar: calendar, historyComplete: recentRunHistoryComplete,
            tracks: recentRunningTracks
        )
        return RunningIntensityNotice(
            assessment, isTimeGoal: running.targetSeconds != nil,
            timeTrialCandidates: RunningIntensity.timeTrialCandidates(runs: runs, today: today, calendar: calendar),
            calendar: calendar
        )
    }
}

#if DEBUG
extension RunningIntensityNotice {
    public enum PreviewScenario: CaseIterable { case race, timeTrial, training, noEstimate }

    public static func preview(_ scenario: PreviewScenario) -> Self {
        let calendar = Calendar(identifier: .gregorian)
        let today = CalendarDay(year: 2026, month: 12, day: 10)
        let start = today.adding(days: -2, calendar: calendar).startDate(in: calendar)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000, targetSeconds: 1_500))
        var runs: [RunActivity] = []
        if scenario != .noEstimate {
            runs = [RunActivity(id: "preview", source: .garmin, startedAt: start, durationSeconds: 720,
                                distanceMeters: 3_000, kind: scenario == .race ? .race : .training,
                                isTimeTrial: scenario == .timeTrial)]
        }
        if scenario == .training {
            runs = [(180.0, 800.0), (750.0, 3_000.0)].enumerated().map { index, effort in
                RunActivity(id: "effort-\(index)", source: .garmin,
                            startedAt: start.addingTimeInterval(-Double(index) * 86_400),
                            durationSeconds: effort.0, distanceMeters: effort.1,
                            laps: [RunLap(distanceMeters: effort.1, durationSeconds: effort.0)])
            }
        }
        return Self(RunningIntensityAssessment.assess(goal: goal, runs: runs, today: today, calendar: calendar),
                    isTimeGoal: true, calendar: calendar)
    }
}
#endif
