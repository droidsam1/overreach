import Analytics
import Domain
import Foundation
import PresentationKit

public struct NextSetAdjustment: Hashable, Sendable {
    public let setID: UUID
    public let title: String
    public let detail: String?
    public let isApplied: Bool
    public var canApply: Bool { replacement != nil }
    let sourceID: UUID
    let replacement: PlannedSet?
}

extension DraftExercise {
    func nextSetAdjustment(incrementKg: Double, allowsIncrease: Bool, format: Format) -> NextSetAdjustment? {
        guard exercise.equipment != .bodyweight, exercise.equipment != .band else { return nil }
        let working = workingSets
        guard let nextIndex = working.firstIndex(where: { !$0.isDone }), nextIndex > 0 else { return nil }
        let next = working[nextIndex]
        let source = working[nextIndex - 1]
        guard let base = prescription(for: next) else { return nil }
        if let accepted = next.effortAdjustedTarget {
            return NextSetAdjustment(
                setID: next.id, title: targetLine(accepted, format: format), detail: nil,
                isApplied: true, sourceID: next.dismissedAdjustmentSource ?? source.id, replacement: nil
            )
        }
        guard !working.suffix(from: nextIndex).contains(where: \.isDone),
              next.weightKg == base.weightKg, next.reps == base.reps, next.rpe == nil,
              next.dismissedAdjustmentSource != source.id, let order = source.completionOrder,
              order == working.compactMap(\.completionOrder).max(),
              let sourceTarget = prescription(for: source), sourceTarget == base else { return nil }
        var observations = [observation(source, target: source.effortAdjustedTarget ?? sourceTarget)]
        if nextIndex >= 2 {
            let previous = working[nextIndex - 2]
            if previous.completionOrder == order - 1, let planned = prescription(for: previous) {
                observations.insert(observation(previous, target: previous.effortAdjustedTarget ?? planned), at: 0)
            }
        }
        guard let proposal = IntraSessionAdjustment.suggest(
            next: base, recent: observations, incrementKg: incrementKg,
            repRange: adjustableRepRange, allowsIncrease: allowsIncrease && isReducedDay != true
        ) else { return nil }
        let changesTarget = proposal.target != base
        let detail = detail(for: proposal.reason, source: source, target: base, format: format)
        let isDifferentLoad = proposal.target.weightKg != base.weightKg
        return NextSetAdjustment(
            setID: next.id, title: changesTarget ? targetLine(proposal.target, format: format) : detail,
            detail: changesTarget ? [detail, isDifferentLoad ? L10n.text("Apply if this weight is available.") : nil]
                .compactMap { $0 }.joined(separator: " ") : nil,
            isApplied: false, sourceID: source.id, replacement: changesTarget ? proposal.target : nil
        )
    }

    private func prescription(for set: DraftSet) -> PlannedSet? {
        guard let index = set.prescriptionIndex, target.sets.indices.contains(index) else { return nil }
        return target.sets[index]
    }

    private func observation(_ set: DraftSet, target: PlannedSet) -> IntraSessionAdjustment.Observation {
        IntraSessionAdjustment.Observation(
            target: target, weightKg: set.weightKg, reps: set.reps, rpe: set.effortWasEntered == true ? set.rpe : nil
        )
    }

    private var adjustableRepRange: ClosedRange<Int>? {
        guard case let .doubleProgression(_, minimum, maximum, _) = scheme else { return nil }
        return max(1, min(minimum, maximum))...max(1, max(minimum, maximum))
    }

    private func targetLine(_ set: PlannedSet, format: Format) -> String {
        let values = L10n.format(
            "{1} × {2} at {3}", set.weightKg.map { format.weight($0) } ?? "–", String(set.reps),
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
