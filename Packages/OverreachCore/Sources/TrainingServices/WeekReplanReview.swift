import Analytics
import Domain
import Foundation

/// A proposal paired with the goal it was calculated for, so confirmation can detect a stale plan.
public struct WeekReplanReview: Hashable, Sendable {
    public let proposal: WeekReplanner.Proposal
    public let originalGoal: TrainingGoal

    public init(proposal: WeekReplanner.Proposal, originalGoal: TrainingGoal) {
        self.proposal = proposal
        self.originalGoal = originalGoal
    }
}

extension TrainingRecord {
    func weekReplan(
        profile: AthleteProfile, now: Date, settings: ReadinessRules.Settings,
        unavailableDays: Set<CalendarDay>, calendar: Calendar
    ) -> WeekReplanReview? {
        guard let goal = profile.goal, !runReadFailed,
              !goal.scheduledRuns.isEmpty || !goal.scheduledStrength.isEmpty else { return nil }

        let today = CalendarDay(now, calendar: calendar)
        let recent = (0..<RecoveryTrend.windowDays).map { today.adding(days: -$0, calendar: calendar) }
        let byDay = Dictionary(checkIns.map { ($0.day, $0) }, uniquingKeysWith: { _, latest in latest })
        let assessments = Dictionary(uniqueKeysWithValues: recent.map { day in
            let assessment = ReadinessAssessment.assess(
                today: day, history: metrics, checkIn: byDay[day], profile: profile, cycle: cycle,
                settings: settings, calendar: calendar, cycleSymptoms: day == today ? cycleSymptoms : nil
            )
            return (day, assessment)
        })
        guard assessments[today]?.reasons.contains(where: \.advisesSkippingTraining) != true else { return nil }
        let lifeStress = checkIns.sorted { $0.day > $1.day }.compactMap(\.reportsLifeStress).first == true
        let inputs = WeekReplanner.Inputs(
            goal: goal, sessions: sessions.filter { $0.isCompleted(through: now) }, recordedRuns: runs,
            readiness: assessments.mapValues(\.level), sickDays: Set(checkIns.filter(\.isSick).map(\.day)),
            lifeStress: lifeStress, unavailableDays: unavailableDays.union(profile.restDays),
            routines: routines, exercises: exercises, effortReports: profile.runEffortReports
        )
        guard let proposal = WeekReplanner.assessment(inputs, today: today, calendar: calendar),
              proposal.changes.isEmpty || profile.declinedWeekReplanKeys?.contains(proposal.key) != true
        else { return nil }
        return WeekReplanReview(proposal: proposal, originalGoal: goal)
    }
}

/// The only mutations the review offers. The plan and its undo record are saved together.
public struct WeekReplanActions: Sendable {
    public enum Failure: Error, Equatable, Sendable {
        case planChanged
        case proposalDeclined
        case effortChoiceRequired
    }

    private let profiles: any ProfileRepository

    public init(profiles: any ProfileRepository) {
        self.profiles = profiles
    }

    public func apply(_ review: WeekReplanReview, easier: Bool = false) async throws {
        guard !review.proposal.changes.isEmpty else { return }
        guard !review.proposal.requiresEasierChoice || easier else { throw Failure.effortChoiceRequired }
        let updated = easier ? review.proposal.easierApplied(to: review.originalGoal)
            : review.proposal.applied(to: review.originalGoal)
        try await profiles.updateProfile { profile in
            if profile.goal == updated { return }
            guard profile.goal == review.originalGoal else { throw Failure.planChanged }
            guard profile.declinedWeekReplanKeys?.contains(review.proposal.key) != true else {
                throw Failure.proposalDeclined
            }
            profile.goal = updated
            profile.weekReplanUndo = WeekReplanUndo(before: review.originalGoal, after: updated)
        }
    }

    public func decline(_ review: WeekReplanReview) async throws {
        guard !review.proposal.changes.isEmpty else { return }
        try await profiles.updateProfile { profile in
            guard profile.goal == review.originalGoal else { throw Failure.planChanged }
            var keys = profile.declinedWeekReplanKeys ?? []
            guard !keys.contains(review.proposal.key) else { return }
            keys.append(review.proposal.key)
            profile.declinedWeekReplanKeys = keys
        }
    }

    public func undo() async throws {
        try await profiles.updateProfile { profile in
            guard let undo = profile.weekReplanUndo else { return }
            guard let goal = profile.goal, undo.applies(to: goal) else { throw Failure.planChanged }
            profile.goal = undo.restoring(goal)
            profile.weekReplanUndo = nil
        }
    }
}
