import Analytics
import Domain
import Foundation
import TrainingServices

extension PlanProjection {
    var postMarathonReturn: PostMarathonReturn.Assessment? {
        guard let goal, let runs = snapshot.runs, let profile = snapshot.profile else { return nil }
        return PostMarathonReturn.assess(
            .init(goal: goal, runs: runs.map { $0.applying(profile.timeTrialRuns ?? []) },
                  sessions: snapshot.strengthSessions, routines: snapshot.routines, exercises: snapshot.exercises,
                  restDays: Set(profile.restDays)),
            today: snapshot.today, now: snapshot.today.adding(days: 1, calendar: snapshot.calendar)
                .startDate(in: snapshot.calendar).addingTimeInterval(-1), calendar: snapshot.calendar
        )
    }

    var runningAssessment: RunningIntensityAssessment? {
        guard let goal, goal.running != nil else { return nil }
        return RunningIntensityAssessment.assess(
            goal: goal, runs: (snapshot.runs ?? []).map { $0.applying(snapshot.profile?.timeTrialRuns ?? []) },
            today: snapshot.today, calendar: snapshot.calendar,
            historyComplete: snapshot.coversPreviousRunningWeek, tracks: snapshot.runningTracks
        )
    }

    /// The running checks Plan shows, for the proposed schedule (ADR-0061).
    private var runningPlanDiagnostics: [PlanEvaluation.Diagnostic] {
        guard let assessment = runningAssessment else { return [] }
        var result = assessment.findings.map { finding -> PlanEvaluation.Diagnostic in
            let day: CalendarDay
            let issue: (code: String, correction: String)
            switch finding {
            case let .manyHardSessions(week, count):
                (day, issue) = (week, ("runHardSessions", "Reduce \(count) hard runs to two or fewer."))
            case let .hardShare(week, _):
                (day, issue) = (week, ("runHardShare", "Keep most running time easy."))
            case let .longRunShare(week, _):
                (day, issue) = (week, ("runLongShare", "Spread running beyond the long run."))
            case let .longRunLength(week, _):
                (day, issue) = (week, ("runLongLength", "Keep the long run to about 150 minutes."))
            case let .weeklyIncrease(week, _):
                (day, issue) = (week, ("runWeeklyIncrease", "Raise weekly running time more slowly."))
            case let .missingTaper(race):
                (day, issue) = (race, ("runTaper", "Cut running volume in the week before the race."))
            case let .missingDurations(week):
                (day, issue) = (week, ("runDurationsMissing", "Give every run a duration."))
            }
            return .init(issue.code, "schedule[\(day)]", issue.correction, evidence: finding.evidence)
        }
        if assessment.realism == .farBeyond {
            result.append(.init("runGoalFarBeyond", "goal.running", "Choose a later date or a slower time.",
                                evidence: RunningIntensity.zoneEvidence))
        }
        return result
    }

    var runningReview: [PlanEvaluation.Diagnostic] {
        runningPlanDiagnostics + (postMarathonDiagnostic.map { [$0] } ?? [])
    }

    private var postMarathonDiagnostic: PlanEvaluation.Diagnostic? {
        guard let returnReview = postMarathonReturn else { return nil }
        let easyReturnAvailable = returnReview.options.contains { option in
            if case .familiarEasy = option { return true }
            return false
        }
        let summary = returnReview.conflicts.map { conflict -> String in
            switch conflict {
            case let .hardRun(_, day, purpose): "\(purpose.rawValue) on \(day)"
            case let .lowerBodyStrength(_, day): "lower-body strength on \(day)"
            }
        }.joined(separator: "; ")
        let action: String
        if returnReview.options.contains(.restDay) {
            action = "Choose rest today; no extra outing is suggested."
        } else if easyReturnAvailable {
            action = "Choose rest or walking, or consider a familiar shorter conversational outing if comfortable."
        } else {
            action = "Choose rest or comfortable walking; no easy run without normal movement and settling soreness."
        }
        let correction = summary.isEmpty
            ? "Confirmed road marathon on \(returnReview.finishDay): \(action)"
            : "After the confirmed road marathon on \(returnReview.finishDay), review: \(summary). \(action)"
        return .init("postMarathonReturn", "schedule", correction, evidence: returnReview.evidence)
    }
}
