import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

public struct DeloadFollowUpCard: Hashable, Sendable {
    public let start: CalendarDay
    public let period: String
    public let summary: String
    public let details: [String]
    public let rationale: String
    public let evidence: String

    public init(_ assessment: DeloadFollowThroughAssessment, format: Format, calendar: Calendar = .current) {
        start = assessment.record.start
        let last = start.adding(days: assessment.record.days - 1, calendar: calendar)
        let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()
        period = L10n.format(
            "Accepted week: {1} – {2}", start.startDate(in: calendar).formatted(style),
            last.startDate(in: calendar).formatted(style)
        )
        summary = L10n.format(
            "Logged: {1} strength sessions, {2} working sets.",
            assessment.logged.sessions, assessment.logged.workingSets
        )
        let plan = assessment.record.forLifeStress == true ? DeloadPlan.stressAware : .standard
        var rows = [L10n.format(
            "Proposed: {1} of usual working sets, about {2} less load, RPE {3} at most.",
            format.number(plan.setMultiplier * 100) + " %", format.number((1 - plan.loadMultiplier) * 100) + " %",
            format.number(plan.maximumRPE)
        ), L10n.text("The proposal was not a fixed weekly set target. Logged work is not proof it was followed.")]
        rows.append(L10n.format(
            "Valid set effort: {1} of {2} working sets. Missing effort stays unknown.",
            assessment.logged.setsWithEffort, assessment.logged.workingSets
        ))
        if let rpe = assessment.logged.averageRPE {
            rows.append(L10n.format("Average recorded set RPE: {1}.", format.number(rpe, maxFractionDigits: 1)))
        }
        if let baseline = assessment.reference {
            rows.append(L10n.format(
                "Preceding equal-length period, same logged exercises and sources: {1} sessions, {2} working sets.",
                baseline.sessions, baseline.workingSets
            ))
        } else {
            rows.append(L10n.text("Comparable strength reference: unknown."))
        }
        rows.append(L10n.format(
            "Additional strength recordings without set logs: {1}. Their sets are unknown.",
            assessment.unloggedStrengthSessions
        ))
        if let runs = assessment.runs {
            rows.append(L10n.format("Running, counted separately: {1} recorded runs.", runs))
        } else {
            rows.append(L10n.text("Running records could not be read."))
        }
        rows.append(L10n.text("Counts describe available logs, not all training or life stress."))
        for lift in assessment.returns.lifts {
            let result = lift.result
            rows.append(L10n.format(
                "{1} returns: {2} matched, {3} more reps, {4} same, {5} fewer, {6} missing.",
                lift.name, result.matched, result.improved, result.unchanged, result.worse, result.missing
            ))
        }
        for week in assessment.returns.weeks {
            let plan = week.record.forLifeStress == true ? DeloadPlan.stressAware : .standard
            let date = week.record.start.startDate(in: calendar).formatted(style)
            rows.append(L10n.format(
                "{1}: proposed {2} of usual sets, logged {3} working sets.",
                date, format.number(plan.setMultiplier * 100) + " %", week.logged.workingSets
            ))
            if let reference = week.reference {
                rows.append(L10n.format("Comparable preceding period: {1} working sets.", reference.workingSets))
                if let reduction = week.loggedReduction {
                    rows.append(L10n.format(
                        "Logged set reduction: {1}. Negative values mean an increase.",
                        format.number(reduction, maxFractionDigits: 1) + " %"
                    ))
                }
            } else {
                rows.append(L10n.text("Comparable preceding set count: unknown."))
            }
            if let answer = week.record.followUp?.answer {
                rows.append(L10n.format("Optional feedback: {1}.", Self.title(answer)))
            }
        }
        if !assessment.returns.lifts.isEmpty {
            rows.append(L10n.text("First-set returns cannot show that a deload caused a change."))
        }
        details = rows
        rationale = L10n.text(
            "Your answer adds context. Logs and feelings cannot show that the easier week caused recovery."
        )
        evidence = assessment.evidence.level.displayName
    }

    public static func title(_ answer: DeloadFollowUp.Answer) -> String {
        switch answer {
        case .fresher: L10n.text("Fresher")
        case .aboutTheSame: L10n.text("About the same")
        case .stillUnusuallyTired: L10n.text("Still unusually tired")
        case .skipped: L10n.text("Skip")
        }
    }
}
