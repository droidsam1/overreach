import Analytics
import Domain
import Foundation

public struct PostMarathonReturnReview: Hashable, Sendable {
    public let proposal: PostMarathonReturn.Proposal
    public init(proposal: PostMarathonReturn.Proposal) { self.proposal = proposal }
}

public struct PostMarathonReturnActions: Sendable {
    public enum Failure: Error, Equatable, Sendable { case planChanged, proposalDeclined }
    private let profiles: any ProfileRepository

    public init(profiles: any ProfileRepository) { self.profiles = profiles }

    public func apply(
        _ review: PostMarathonReturnReview,
        alternative: PostMarathonReturn.Alternative = .easier
    ) async throws {
        let updatedGoal = switch alternative {
        case .easier: review.proposal.updatedGoal
        case .postpone: review.proposal.postponedGoal
        }
        try await profiles.updateProfile { profile in
            if profile.goal == updatedGoal { return }
            guard profile.goal == review.proposal.originalGoal else { throw Failure.planChanged }
            guard profile.declinedWeekReplanKeys?.contains(review.proposal.key) != true else {
                throw Failure.proposalDeclined
            }
            profile.goal = updatedGoal
            profile.postMarathonReturnHandledFinishDay = review.proposal.assessment.finishDay
            profile.postMarathonReturnUndo = WeekReplanUndo(
                before: review.proposal.originalGoal, after: updatedGoal
            )
        }
    }

    public func decline(_ review: PostMarathonReturnReview) async throws {
        try await profiles.updateProfile { profile in
            guard profile.goal == review.proposal.originalGoal else { throw Failure.planChanged }
            var keys = profile.declinedWeekReplanKeys ?? []
            guard !keys.contains(review.proposal.key) else { return }
            keys.append(review.proposal.key)
            profile.declinedWeekReplanKeys = keys
            profile.postMarathonReturnHandledFinishDay = review.proposal.assessment.finishDay
        }
    }

    public func undo() async throws {
        try await profiles.updateProfile { profile in
            guard let undo = profile.postMarathonReturnUndo else { return }
            guard let goal = profile.goal, undo.applies(to: goal) else { throw Failure.planChanged }
            profile.goal = undo.restoring(goal)
            profile.postMarathonReturnUndo = nil
            profile.postMarathonReturnHandledFinishDay = nil
        }
    }
}
