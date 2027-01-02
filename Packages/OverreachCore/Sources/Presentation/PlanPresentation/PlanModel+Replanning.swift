import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

extension PlanModel {
    public func applyWeekReplan(_ details: WeekReplanDetails) async {
        guard weekReplanDetails?.review == details.review else { return }
        guard await refreshWeekReview(details) else { return }
        await saveWeekReplan { try await $0.apply(details.review) }
    }

    public func applyEasierWeekReplan(_ details: WeekReplanDetails) async {
        guard weekReplanDetails?.review == details.review else { return }
        guard await refreshWeekReview(details) else { return }
        await saveWeekReplan { try await $0.apply(details.review, easier: true) }
    }

    /// Re-read recovery inputs before accepting a proposal that may have been open for a while.
    private func refreshWeekReview(_ details: WeekReplanDetails) async -> Bool {
        guard !isSavingProfile else { return false }
        await load()
        guard weekReplanDetails?.review == details.review else {
            errorMessage = L10n.text("Your plan changed. Review the latest schedule.")
            return false
        }
        return true
    }

    public func declineWeekReplan(_ details: WeekReplanDetails) async {
        guard weekReplanDetails?.review == details.review else { return }
        await saveWeekReplan { try await $0.decline(details.review) }
    }

    public func undoWeekReplan() async {
        guard canUndoWeekReplan else { return }
        await saveWeekReplan { try await $0.undo() }
    }

    public func applyPostMarathonReturn(
        alternative: PostMarathonReturn.Alternative = .easier
    ) async {
        guard let review = postMarathonReturnReview else { return }
        await savePostMarathonReturn { try await $0.apply(review, alternative: alternative) }
    }

    public func declinePostMarathonReturn() async {
        guard let review = postMarathonReturnReview else { return }
        await savePostMarathonReturn { try await $0.decline(review) }
    }

    public func undoPostMarathonReturn() async { await savePostMarathonReturn { try await $0.undo() } }

    private func savePostMarathonReturn(
        _ action: (PostMarathonReturnActions) async throws -> Void
    ) async {
        guard !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await action(PostMarathonReturnActions(profiles: profiles))
            await attempt.finish(.succeeded)
            savedChangeCount += 1
            await load()
        } catch is PostMarathonReturnActions.Failure {
            await attempt.finish(.failed(reason: .conflict))
            await load()
            errorMessage = L10n.text("Your plan changed. Review the latest schedule.")
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }

    func loadPostMarathonReturn(now: Date, profile: AthleteProfile, load: UUID) async {
        guard profile.goal?.scheduledRuns.contains(where: { $0.isConfirmedRoadMarathon }) == true,
              let snapshot = await weekReplanLoader?.load(now: now, profile: profile, calendar: calendar),
              activeLoad == load else { return }
        var record = snapshot.record
        record.routines = availableRoutines
        record.exercises = catalog
        guard let review = record.postMarathonReturnReview(
            profile: profile, today: CalendarDay(now, calendar: calendar), now: now, calendar: calendar
        ) else {
            postMarathonReturnReview = nil
            return
        }
        postMarathonReturnReview = review
    }

    private func saveWeekReplan(_ action: (WeekReplanActions) async throws -> Void) async {
        guard !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await action(WeekReplanActions(profiles: profiles))
            await attempt.finish(.succeeded)
            savedChangeCount += 1
            await load()
        } catch WeekReplanActions.Failure.planChanged, WeekReplanActions.Failure.proposalDeclined {
            await attempt.finish(.failed(reason: .conflict))
            await load()
            errorMessage = L10n.text("Your plan changed. Review the latest schedule.")
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }
}
