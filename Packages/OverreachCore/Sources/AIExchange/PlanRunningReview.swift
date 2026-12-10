import Analytics
import Domain
import Foundation
import TrainingServices

extension PlanProjection {
    var runningAssessment: RunningIntensityAssessment? {
        guard let goal, goal.running != nil else { return nil }
        return RunningIntensityAssessment.assess(
            goal: goal, runs: (snapshot.runs ?? []).map { $0.applying(snapshot.profile?.timeTrialRuns ?? []) },
            today: snapshot.today, calendar: snapshot.calendar,
            historyComplete: snapshot.coversPreviousRunningWeek, tracks: snapshot.runningTracks
        )
    }

    /// The running checks Plan shows, for the proposed schedule (ADR-0061).
    var runningReview: [PlanEvaluation.Diagnostic] {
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
}
