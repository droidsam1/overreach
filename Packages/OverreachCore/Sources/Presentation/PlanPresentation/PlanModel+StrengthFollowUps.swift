import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

extension PlanModel {
    public func toggleSpecialization(_ muscle: MuscleGroup) async {
        guard let block = currentBlock, specializationOptions.contains(where: { $0.value == muscle }) else { return }
        let adds = !specializedMuscles.contains(muscle)
        await persist { stored in
            guard let index = stored.declaredBlocks.lastIndex(where: {
                $0.isDeclared == block.isDeclared && $0.start == block.start && $0.focus == block.focus
            }) else { return }
            var muscles = stored.declaredBlocks[index].specializedMuscles ?? []
            if adds { muscles.insert(muscle) } else { muscles.remove(muscle) }
            stored.declaredBlocks[index].specializedMuscles = muscles.isEmpty ? nil : muscles
        }
    }

    public func dismissMuscleBalance(_ id: String) {
        guard let scope = balanceDismissalScope else { return }
        dismissals.dismiss(id, in: scope)
        muscleBalanceRows.removeAll { $0.id == id }
    }

    public func reviewDeload(id: DeloadRow.Identifier, accepted: Bool) async {
        guard !isReviewingDeload, let period = deloads.first(where: {
            $0.start == id.start && $0.discipline == id.discipline && $0.needsConfirmation
        }) else { return }
        isReviewingDeload = true
        defer { isReviewingDeload = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            let decision = DeloadDecision(
                start: period.start, end: period.end, reason: period.reason, accepted: accepted,
                discipline: period.discipline
            )
            try await profiles.updateProfile { $0.recordDeloadDecision(decision) }
            await attempt.finish(.succeeded)
            savedChangeCount += 1
            await load()
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }

    /// Current stalled lifts, the longest-stalled first, each with one next step.
    public var liftsToUnblockRows: [LiftToUnblockRow] {
        stalledLifts.map { lift in
            LiftToUnblockRow(
                lift: lift, name: exerciseNames[lift.exerciseID] ?? L10n.text("An exercise"),
                applied: changedLifts.contains(lift.exerciseID), calendar: calendar,
                format: Format(weightUnit: profile.weightUnit)
            )
        }
    }

    func updateMuscleBalance(
        block: TrainingBlock?, routines: [Routine], exercises: [UUID: Exercise], settings: [UUID: ProgressionSettings]
    ) {
        muscleBalanceRows = []
        balanceDismissalScope = nil
        guard let block, block.isDeclared else { return }
        let scope = "plan.\(block.start)"
        balanceDismissalScope = scope
        let findings = MuscleBalance.findings(
            plan: block, routines: routines, exercises: exercises, exerciseSettings: settings, profile: profile,
            evaluationDay: CalendarDay(clock(), calendar: calendar)
        )
        muscleBalanceRows = dismissals.visible(MuscleBalanceAudit.rows(
            for: findings.filter {
                $0.rule != .lowVolume || profile.goal?.kind == .hypertrophy || profile.goal?.kind == .general
                    || profile.goal == nil
            }, planned: true
        ), in: scope)
    }

    /// Saves the setting change behind the lift's next step (after the user confirmed `LiftChange`).
    public func applyNextStep(for exerciseID: UUID) async {
        guard !isApplyingLiftChange, !changedLifts.contains(exerciseID),
              let lift = stalledLifts.first(where: { $0.exerciseID == exerciseID }),
              let step = lift.nextStep, let settings = lift.applying(step) else { return }
        isApplyingLiftChange = true
        defer { isApplyingLiftChange = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await progression.save(settings, for: exerciseID)
            await attempt.finish(.succeeded)
            savedChangeCount += 1
            changedLifts.insert(exerciseID)
            errorMessage = nil
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save the exercise settings. Try again.")
        }
    }
}
