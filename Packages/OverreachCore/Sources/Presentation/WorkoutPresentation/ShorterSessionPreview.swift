import Analytics
import Domain
import Foundation
import PresentationKit

/// Device-local undo metadata, separate from portable workout history and backups.
struct ShorterSessionUndo: Codable, Sendable {
    let exercises: [DraftExercise]
    let removedIDs: Set<UUID>
}

public struct ShorterSessionPreview: Sendable {
    public struct Row: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let sets: String
        public let time: String
    }

    let original: [DraftExercise]
    let pairSnapshot: [ExercisePair]
    let proposal: ShorterSession.Proposal
    public let rows: [Row]
    public let time: String
    public let message: String
    public var canApply: Bool { proposal.status == .withinEstimate && !proposal.removedIDs.isEmpty }
    public var uncertainty: String {
        L10n.text("Estimated remaining time only. Rep-based and distance-only sets use a 30-second allowance. "
            + "Equipment changes, waiting and unlisted warm-ups are unknown. "
            + "Keep your usual rest and rep speed; no finish time is guaranteed.")
    }
    public var reason: String {
        L10n.text("Protect your selected exercises and reduce later work first. The two-set floor and trimming "
            + "order are coaching defaults, not a proven minimum dose or a promise of equal gains. (heuristic)")
    }
    public var disclaimer: String { HealthAdviceText.disclaimer }
}

extension WorkoutModel {
    public func shorterSessionPreview(
        minutes: Int, protected: Set<UUID>, allowOmission: Bool
    ) -> ShorterSessionPreview {
        let work = exercises.map { exercise in
            ShorterSession.ExerciseWork(
                id: exercise.id, rows: exercise.sets.map { set in
                    ShorterSession.Row(
                        id: set.id, durationSeconds: set.durationSeconds,
                        isFixed: set.hasManualTarget == true || set.rpe != nil || set.effortAdjustedTarget != nil,
                        isWarmUp: set.isWarmUp, isCompleted: set.isDone || set.isSkipped == true
                    )
                }, restSeconds: exercise.restPrescription.seconds,
                unilateral: exercise.exercise.effectiveProgressionProfile == .unilateral
            )
        }
        let draftPairs = pairs.compactMap { pair -> ExercisePair? in
            guard let first = exercises.first(where: { $0.exercise.id == pair.first }),
                  let second = exercises.first(where: { $0.exercise.id == pair.second }) else { return nil }
            return ExercisePair(id: pair.id, first: first.id, second: second.id,
                                transitionSeconds: pair.transitionSeconds, roundSeconds: pair.roundSeconds,
                                firstRecoverySeconds: pair.firstRecoverySeconds,
                                secondRecoverySeconds: pair.secondRecoverySeconds)
        }
        let proposal = ShorterSession.propose(work, protected: protected, budgetSeconds: Double(minutes) * 60,
                                              allowOmission: allowOmission, remainingRestSeconds: rest.remainingSeconds,
                                              pairs: draftPairs)
        let message = switch proposal.status {
        case .needsPriorities:
            L10n.text("Select the exercises you want to protect before previewing a shorter session.")
        case .exceedsBudget: L10n.text("Protected work exceeds this budget. Adjust your priorities or allow more time.")
        case .invalidBudget: L10n.text("Choose a positive time budget.")
        case .withinEstimate: L10n.text("Review the changed sets before applying. Only this workout changes.")
        }
        let rows = zip(exercises, zip(proposal.before, proposal.after)).map { exercise, pair in
            ShorterSessionPreview.Row(
                id: exercise.id, name: exercise.name,
                sets: L10n.format("Working sets: {1} to {2}", pair.0.rows.filter { !$0.isWarmUp }.count,
                                  pair.1.rows.filter { !$0.isWarmUp }.count),
                time: pairs.contains(where: { $0.contains(exercise.exercise.id) })
                    ? L10n.text("Pair timing is included in the session total.")
                    : L10n.format("Estimated minutes: {1} to {2}", Self.estimatedMinutes(pair.0.seconds),
                                  Self.estimatedMinutes(pair.1.seconds))
            )
        }
        return ShorterSessionPreview(
            original: exercises, pairSnapshot: pairs, proposal: proposal, rows: rows,
            time: L10n.format("Estimated remaining minutes: {1} to {2}", Self.estimatedMinutes(proposal.beforeSeconds),
                              Self.estimatedMinutes(proposal.afterSeconds)), message: message
        )
    }

    private static func estimatedMinutes(_ seconds: Double) -> Int {
        Int(min(Double(Int32.max), max(0, seconds / 60).rounded(.up)))
    }

    /// Reject stale/replayed previews. Draft recovery stores the original rows for a later undo.
    @discardableResult
    public func applyShorterSession(_ preview: ShorterSessionPreview) -> Bool {
        guard isSessionActive, !isSavingSession, !canUndoShortening, preview.canApply,
              exercises == preview.original, pairs == preview.pairSnapshot else { return false }
        let removed = preview.proposal.removedIDs
        setsBeforeShortening = ShorterSessionUndo(exercises: exercises, removedIDs: removed)
        exercises = exercises.map { original in
            guard original.sets.contains(where: { removed.contains($0.id) }) else { return original }
            var exercise = original
            exercise.sets.removeAll { removed.contains($0.id) }
            let remaining = exercise.workingSets
            let targets = remaining.compactMap { set -> PlannedSet? in
                guard let index = original.workingSets.firstIndex(where: { $0.id == set.id }),
                      index < original.target.sets.count else { return nil }
                return original.target.sets[index]
            }
            exercise.target = ExerciseTarget(sets: targets, reasons: original.target.reasons)
            exercise.unavailableSetIndices = remaining.enumerated().compactMap { index, set in
                guard let old = original.workingSets.firstIndex(where: { $0.id == set.id }),
                      original.unavailableSetIndices?.contains(old) == true else { return nil }
                return index
            }
            for index in exercise.sets.indices where !exercise.sets[index].isWarmUp {
                exercise.sets[index].prescriptionIndex = remaining.firstIndex { $0.id == exercise.sets[index].id }
            }
            exercise.isReducedDay = true
            exercise.isVolumeTrialReduction = false
            return exercise
        }
        refreshPairAfterShortening()
        return true
    }

    private func refreshPairAfterShortening() {
        guard let source = rest.draft?.exerciseID else { return }
        pairedSetsChanged(in: source)
    }

    /// Restore removed rows while retaining edits, new rows and completions made since confirmation.
    public func undoShorterSession() {
        guard isSessionActive, !isSavingSession, let undo = setsBeforeShortening else { return }
        exercises = exercises.map { current in
            guard let original = undo.exercises.first(where: { $0.id == current.id }),
                  original.sets.contains(where: { undo.removedIDs.contains($0.id) }) else { return current }
            var restored = current
            let live = Dictionary(current.sets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            restored.sets = original.sets.filter { live[$0.id] != nil || undo.removedIDs.contains($0.id) }
                .map { live[$0.id] ?? $0 }
                + current.sets.filter { row in !original.sets.contains { $0.id == row.id } }
            let targets = restored.workingSets.compactMap { row -> PlannedSet? in
                if let index = current.workingSets.firstIndex(where: { $0.id == row.id }),
                   index < current.target.sets.count { return current.target.sets[index] }
                guard let index = original.workingSets.firstIndex(where: { $0.id == row.id }),
                      index < original.target.sets.count else { return nil }
                return original.target.sets[index]
            }
            restored.target = ExerciseTarget(sets: targets, reasons: current.target.reasons)
            for index in restored.sets.indices where !restored.sets[index].isWarmUp {
                let id = restored.sets[index].id
                restored.sets[index].prescriptionIndex = restored.workingSets.firstIndex { $0.id == id }
            }
            restored.unavailableSetIndices = restored.workingSets.enumerated().compactMap { index, row in
                if let currentIndex = current.workingSets.firstIndex(where: { $0.id == row.id }) {
                    return current.unavailableSetIndices?.contains(currentIndex) == true ? index : nil
                }
                guard let oldIndex = original.workingSets.firstIndex(where: { $0.id == row.id }) else { return nil }
                return original.unavailableSetIndices?.contains(oldIndex) == true ? index : nil
            }
            if restored.unavailableSetIndices?.isEmpty == true, original.unavailableSetIndices == nil {
                restored.unavailableSetIndices = nil
            }
            restored.isReducedDay = original.isReducedDay
            restored.isVolumeTrialReduction = original.isVolumeTrialReduction
            return restored
        }
        setsBeforeShortening = nil
        refreshPairAfterShortening()
    }
}
