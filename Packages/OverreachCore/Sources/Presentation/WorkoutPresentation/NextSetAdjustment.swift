import Analytics
import Domain
import Foundation
import PresentationKit

public struct NextSetAdjustment: Hashable, Sendable {
    public let setID: UUID
    public let title: String
    public let detail: String?
    public let isApplied: Bool
    /// `nil` when unknown: a row rebuilt from the draft does not say which revision produced it.
    public internal(set) var policy: PolicyRevision?
    public var canApply: Bool { !isApplied && replacement != nil }
    public var canApplyToMatchingSets: Bool { !matchingSetIDs.isEmpty }
    let sourceID: UUID
    /// The prescription the suggestion would change.
    let base: PlannedSet
    let replacement: PlannedSet?
    let reason: String?
    let matchingSetIDs: [UUID]
}

extension DraftExercise {
    func nextSetAdjustment(incrementKg: Double, allowsIncrease: Bool, format: Format) -> NextSetAdjustment? {
        let working = workingSets
        guard let nextIndex = working.firstIndex(where: { !$0.isDone }), nextIndex > 0 else { return nil }
        let next = working[nextIndex]
        let source = working[nextIndex - 1]
        guard source.isDropSet != true, next.isDropSet != true else { return nil }
        guard let base = prescription(for: next) else { return nil }
        if let applied = appliedAdjustment(for: next.id, format: format) { return applied }
        guard !working.suffix(from: nextIndex).contains(where: \.isDone),
              isUntouched(next, matching: base),
              next.dismissedAdjustmentSource != source.id, let order = source.completionOrder,
              order == working.compactMap(\.completionOrder).max(),
              let sourceTarget = prescription(for: source), sourceTarget == base else { return nil }
        var observations = [observation(source, target: source.effortAdjustedTarget ?? sourceTarget)]
        if nextIndex >= 2 {
            let previous = working[nextIndex - 2]
            if previous.isDropSet != true, previous.completionOrder == order - 1,
               let planned = prescription(for: previous) {
                observations.insert(observation(previous, target: previous.effortAdjustedTarget ?? planned), at: 0)
            }
        }
        guard let proposal = IntraSessionAdjustment.suggest(
            next: base, recent: observations, incrementKg: incrementKg,
            repRange: adjustableRepRange, allowsIncrease: allowsIncrease && isReducedDay != true,
            repsOnly: adjustsRepsOnly(base)
        ) else { return nil }
        let changesTarget = proposal.target != base
        let detail = proposal.reason == .editNextSet && adjustsRepsOnly(base)
            ? L10n.text("Review the reps for the next set.")
            : detail(for: proposal.reason, source: source, target: base, format: format)
        let isDifferentLoad = proposal.target.weightKg != base.weightKg
        return NextSetAdjustment(
            setID: next.id, title: changesTarget ? targetLine(proposal.target, format: format) : detail,
            detail: changesTarget ? [detail, isDifferentLoad ? L10n.text("Apply if this weight is available.") : nil]
                .compactMap { $0 }.joined(separator: " ") : nil,
            isApplied: false, policy: proposal.policy, sourceID: source.id, base: base,
            replacement: changesTarget ? proposal.target : nil,
            reason: detail, matchingSetIDs: changesTarget ? matchingSets(after: next.id, base: base) : []
        )
    }

    func appliedAdjustment(for setID: UUID, format: Format) -> NextSetAdjustment? {
        guard let set = sets.first(where: { $0.id == setID }), !set.isDone,
              let sourceID = set.dismissedAdjustmentSource,
              let accepted = set.effortAdjustedTarget, let base = prescription(for: set) else { return nil }
        let isNext = workingSets.first(where: { !$0.isDone })?.id == setID
        let canExtend = isNext && set.hasManualTarget != true
            && set.weightKg == accepted.weightKg && set.reps == accepted.reps && set.rpe == nil
        let match = canExtend ? matchingSets(after: setID, base: base) : []
        let wasAutomatic = set.automaticTarget == accepted
        let title = targetLine(accepted, format: format)
        return NextSetAdjustment(
            setID: setID, title: wasAutomatic ? L10n.format("Automatically adjusted · {1}", title) : title,
            detail: set.adjustmentReason,
            isApplied: true, policy: nil, sourceID: sourceID, base: base, replacement: accepted,
            reason: set.adjustmentReason, matchingSetIDs: match
        )
    }

    private func matchingSets(after setID: UUID, base: PlannedSet) -> [UUID] {
        let working = workingSets
        guard let index = working.firstIndex(where: { $0.id == setID }) else { return [] }
        let pending = working.dropFirst(index + 1)
        guard !pending.contains(where: \.isDone) else { return [] }
        return pending.filter {
            $0.isDropSet != true && isUntouched($0, matching: base) && $0.dismissedAdjustmentSource == nil
        }
            .map(\.id)
    }

    private func isUntouched(_ set: DraftSet, matching base: PlannedSet) -> Bool {
        prescription(for: set) == base && set.weightKg == base.weightKg && set.reps == base.reps
            && set.rpe == nil && set.hasManualTarget != true && set.effortAdjustedTarget == nil
    }

    func prescription(for set: DraftSet) -> PlannedSet? {
        guard let index = set.prescriptionIndex, target.sets.indices.contains(index) else { return nil }
        return target.sets[index]
    }

    private func observation(_ set: DraftSet, target: PlannedSet) -> IntraSessionAdjustment.Observation {
        IntraSessionAdjustment.Observation(
            target: target, weightKg: set.weightKg, reps: set.reps, rpe: set.effortWasEntered == true ? set.rpe : nil
        )
    }

    /// Band and assisted loads are not the athlete's lifted weight, and unloaded work has none to change.
    private func adjustsRepsOnly(_ target: PlannedSet) -> Bool {
        exercise.equipment == .band || exercise.effectiveProgressionProfile == .assistedBodyweight
            || exercise.equipment == .bodyweight && (target.weightKg ?? 0) <= 0
    }

    private var adjustableRepRange: ClosedRange<Int>? {
        guard case let .doubleProgression(_, minimum, maximum, _) = scheme else { return nil }
        return max(1, min(minimum, maximum))...max(1, max(minimum, maximum))
    }

    private func targetLine(_ set: PlannedSet, format: Format) -> String {
        guard let weight = set.weightKg, weight > 0 else {
            return L10n.format(
                "Next set: {1} reps at {2}", String(set.reps), effortScale.text(rpe: set.targetRPE, format: format)
            )
        }
        let values = L10n.format(
            "{1} × {2} at {3}", format.weight(weight), String(set.reps),
            effortScale.text(rpe: set.targetRPE, format: format)
        )
        return L10n.format("Next set: {1}", values)
    }

    private func detail(
        for reason: IntraSessionAdjustment.Reason, source: DraftSet, target: PlannedSet, format: Format
    ) -> String {
        switch reason {
        case .repeatedLowEffort:
            return L10n.text("Two sets felt easier than planned.")
        case .repeatedHighEffort:
            return L10n.text("Two sets felt harder than planned.")
        case .restBeforeNextSet:
            return L10n.text("The last set felt harder than planned. Use the suggested rest before the next set.")
        case .editNextSet:
            return L10n.text("Review the weight or reps for the next set.")
        case .immediateReduction:
            if let reps = source.reps, reps < target.reps {
                return L10n.format("You logged {1} of {2} reps.", String(reps), String(target.reps))
            }
            guard let rpe = source.rpe else { return L10n.text("Review the weight or reps for the next set.") }
            let actual = effortScale.text(rpe: rpe, format: format)
            let suggested = effortScale.text(rpe: target.targetRPE, format: format)
            return L10n.format("You logged {1}. The target was {2}.", actual, suggested)
        }
    }
}

extension PlannedSet {
    var recorded: RecordedExerciseTarget.Set {
        .init(weightKg: weightKg, reps: reps, targetRPE: targetRPE)
    }
}
