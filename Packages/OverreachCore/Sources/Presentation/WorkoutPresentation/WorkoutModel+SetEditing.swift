import Analytics
import Domain
import Foundation
import PresentationKit

extension WorkoutModel {
    /// Adds warm-up sets before the working sets of an exercise: the suggested warm-up when none was logged yet,
    /// otherwise one more warm-up set (see `DraftExercise.addWarmUpTitle`).
    public func addWarmUp(to exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        if exercises[index].canAddWarmUp {
            exercises[index].sets.insert(contentsOf: Self.draftSets(exercises[index].warmUpPlan), at: 0)
        } else {
            exercises[index].addWarmUpSet()
        }
        pairedSetsChanged(in: exerciseID)
    }

    /// Moves exercises as a list's reorder does: `destination` is an offset in the list before the move. Sets,
    /// targets and suggested warm-ups stay as they are, so nothing typed is lost.
    public func moveExercises(from source: IndexSet, to destination: Int) {
        guard !source.isEmpty, source.allSatisfy(exercises.indices.contains),
              (0...exercises.count).contains(destination) else { return }
        let moved = source.map { exercises[$0] }
        var remaining = exercises.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moved, at: destination - source.count(in: 0..<destination))
        exercises = remaining
        reconcilePairs()
    }

    /// Whether `moveExercise(_:by:)` can move the exercise that far (e.g. -1 = one place up).
    public func canMoveExercise(_ exerciseID: DraftExercise.ID, by offset: Int) -> Bool {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return false }
        return offset != 0 && exercises.indices.contains(index + offset)
    }

    /// Moves an exercise so it ends at `index` of the session (0 = first), as a drag and drop does.
    public func moveExercise(_ exerciseID: DraftExercise.ID, toIndex index: Int) {
        guard let current = exercises.firstIndex(where: { $0.id == exerciseID }),
              exercises.indices.contains(index), index != current else { return }
        moveExercises(from: [current], to: index > current ? index + 1 : index)
    }

    /// Moves one exercise up (negative) or down (positive) in the session.
    public func moveExercise(_ exerciseID: DraftExercise.ID, by offset: Int) {
        guard canMoveExercise(exerciseID, by: offset),
              let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        let target = index + offset
        moveExercises(from: [index], to: offset > 0 ? target + 1 : target)
    }

    /// Fills the open working sets with last time's weight and reps, when the athlete asks for it.
    public func useLastTime(for exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }), exercises[index].canUseLastTime else {
            return
        }
        exercises[index].useLastTime()
    }

    public func removeExercise(_ exerciseID: DraftExercise.ID) {
        if let exercise = exercises.first(where: { $0.id == exerciseID }) {
            if let pair = pairs.first(where: { $0.contains(exercise.exercise.id) }) { unpair(pair.id) }
        }
        exercises.removeAll { $0.id == exerciseID }
        rest.stop(exerciseID: exerciseID)
    }

    /// Adds a working set copying the last working set's values.
    public func addSet(to exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        let last = exercises[index].sets.last { !$0.isWarmUp }
        exercises[index].sets.append(DraftSet(
            weightKg: last?.weightKg, reps: last?.reps,
            durationSeconds: last?.durationSeconds, distanceMeters: last?.distanceMeters
        ))
        pairedSetsChanged(in: exerciseID)
    }

    public func removeSet(_ setID: DraftSet.ID, from exerciseID: DraftExercise.ID) {
        guard let index = exercises.firstIndex(where: { $0.id == exerciseID }) else { return }
        exercises[index].sets.removeAll { $0.id == setID }
        rest.stop(setID: setID)
        pairedSetsChanged(in: exerciseID)
    }

    public func setEffort(_ rpe: Double?, for setID: DraftSet.ID, in exerciseID: DraftExercise.ID) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }) else { return }
        var set = exercises[index].sets[setIndex]
        set.rpe = rpe
        set.effortWasEntered = rpe != nil
        exercises[index].sets[setIndex] = set
        if set.isDone { autoAdjust(after: setID, in: exerciseID) }
    }

    public func nextSetAdjustment(for id: DraftExercise.ID) -> NextSetAdjustment? {
        exercises.first(where: { $0.id == id }).flatMap { nextSetAdjustment(in: $0) }
    }

    /// The rule on `exercise` as given, which may not be the one on screen.
    func nextSetAdjustment(in exercise: DraftExercise) -> NextSetAdjustment? {
        let increment = exercise.appliedSettings?.incrementKg
            ?? ProgressionSettings.defaultIncrement(for: exercise.exercise.equipment, weightUnit: weightUnit)
        var adjustment = exercise.nextSetAdjustment(
            incrementKg: increment, allowsIncrease: rotationRPECap == nil && !sessionDose.isReduced,
            format: format
        )
        if let installedPolicy, adjustment?.policy != nil { adjustment?.policy = installedPolicy }
        return adjustment
    }

    public func appliedNextSetAdjustment(for setID: DraftSet.ID, in id: DraftExercise.ID) -> NextSetAdjustment? {
        exercises.first(where: { $0.id == id })?.appliedAdjustment(for: setID, format: format)
    }

    private func autoAdjust(after sourceID: DraftSet.ID, in id: DraftExercise.ID) {
        guard autoAdjustPendingSets, let adjustment = nextSetAdjustment(for: id),
              adjustment.canApply, adjustment.sourceID == sourceID else { return }
        applyNextSetAdjustment(adjustment, to: id, automatically: true)
    }

    public func applyNextSetAdjustment(
        _ adjustment: NextSetAdjustment, to id: DraftExercise.ID, matching: Bool = false
    ) {
        applyNextSetAdjustment(adjustment, to: id, matching: matching, automatically: false)
    }

    private func applyNextSetAdjustment(
        _ adjustment: NextSetAdjustment, to id: DraftExercise.ID, matching: Bool = false, automatically: Bool
    ) {
        guard !isSavingSession, nextSetAdjustment(for: id) == adjustment,
              let index = exercises.firstIndex(where: { $0.id == id }),
              let proposed = adjustment.replacement else { return }
        var exercise = exercises[index]
        let positions = exercise.sets.indices.filter { position in
            let set = exercise.sets[position]
            return (!adjustment.isApplied && set.id == adjustment.setID)
                || (matching && adjustment.matchingSetIDs.contains(set.id))
        }
        var appliedSetIDs: [UUID] = []
        for position in positions {
            var set = exercise.sets[position]
            if automatically, let base = exercise.prescription(for: set) {
                guard set.automaticTarget == nil else { continue }
                set.automaticTarget = proposed
                set.automaticIncrease = (proposed.weightKg ?? 0) > (base.weightKg ?? 0)
                    || proposed.reps > base.reps
            }
            set.weightKg = proposed.weightKg
            set.reps = proposed.reps
            set.effortAdjustedTarget = proposed
            set.adjustmentReason = adjustment.reason
            set.dismissedAdjustmentSource = adjustment.sourceID
            exercise.sets[position] = set
            appliedSetIDs.append(set.id)
        }
        record {
            $0.apply(adjustment, to: appliedSetIDs, automatically: automatically, entryID: id, at: clock())
        }
        if !positions.isEmpty { exercises[index] = exercise }
    }

    public func keepNextSetTarget(_ adjustment: NextSetAdjustment, in id: DraftExercise.ID) {
        guard !isSavingSession, nextSetAdjustment(for: id) == adjustment, !adjustment.isApplied,
              let exercise = exercises.firstIndex(where: { $0.id == id }),
              let position = exercises[exercise].sets.firstIndex(where: { $0.id == adjustment.setID }) else { return }
        record {
            $0.show(adjustment, entryID: id, at: clock())
            $0.dismiss(adjustment.setID, source: adjustment.sourceID)
        }
        exercises[exercise].sets[position].dismissedAdjustmentSource = adjustment.sourceID
        exercises[exercise].sets[position].hasManualTarget = true
    }

    public func undoNextSetAdjustment(_ adjustment: NextSetAdjustment, in id: DraftExercise.ID) {
        guard !isSavingSession, appliedNextSetAdjustment(for: adjustment.setID, in: id) == adjustment,
              let exercise = exercises.firstIndex(where: { $0.id == id }),
              let position = exercises[exercise].sets.firstIndex(where: { $0.id == adjustment.setID }) else { return }
        var set = exercises[exercise].sets[position]
        guard let original = exercises[exercise].prescription(for: set) else { return }
        record { $0.dismiss(adjustment.setID, source: adjustment.sourceID) }
        if set.weightKg == set.effortAdjustedTarget?.weightKg { set.weightKg = original.weightKg }
        if set.reps == set.effortAdjustedTarget?.reps { set.reps = original.reps }
        set.effortAdjustedTarget = nil
        set.adjustmentReason = nil
        set.hasManualTarget = true
        exercises[exercise].sets[position] = set
    }

    /// Marks a set as performed, which starts the rest (not after warm-ups), or undoes it, which stops the rest it
    /// started.
    public func setDone(_ isDone: Bool, set setID: DraftSet.ID, in exerciseID: DraftExercise.ID) {
        guard !isSavingSession, let index = exercises.firstIndex(where: { $0.id == exerciseID }),
              let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }),
              exercises[index].sets[setIndex].isDone != isDone else { return }
        var set = exercises[index].sets[setIndex]
        set.isDone = isDone
        set.isSkipped = nil
        set.completedAt = isDone ? clock() : nil
        set.completionOrder = isDone ? (exercises.flatMap(\.sets).compactMap(\.completionOrder).max() ?? 0) + 1 : nil
        exercises[index].sets[setIndex] = set
        if isDone {
            trace(.workoutLog, .succeeded)
            if !exercises[index].sets[setIndex].isWarmUp {
                autoAdjust(after: setID, in: exerciseID)
                if !startPairRest(after: setID, in: exercises[index]) {
                    rest.start(after: setID, of: exercises[index])
                }
            }
        } else {
            rest.stop(setID: setID)
            if let pair = pairs.first(where: { $0.contains(exercises[index].exercise.id) }) {
                refreshPairRest(pair)
            }
        }
    }
}
