import Analytics

import Domain

import Foundation

import Observation

/// Create or edit a routine. Nothing is stored until `save()`.
import PresentationKit

@MainActor
@Observable
public final class RoutineEditorModel: Identifiable {
    public let id: UUID
    public var name: String
    /// `nil` = automatic.
    public var focus: TrainingFocus?
    public private(set) var exerciseIDs: [UUID]
    /// Kept as they are: the editor does not change sets and reps (they come from a plan).
    private let prescriptions: [RoutinePrescription]
    private let kind: Routine.Kind?
    private let holds: [RoutineHold]
    public private(set) var pairs: [ExercisePair] = []

    public let focusOptions: [Option<TrainingFocus>] = Option.trainingFocuses
    public let isNew: Bool

    private let list: RoutinesModel
    private let original: Routine?
    public var earlierWorkCanMove = false {
        didSet { orderProposal = nil }
    }
    public private(set) var orderProposal: PriorityExerciseOrder.Proposal?
    public private(set) var orderMessage: String?
    private var appliedOrder = false

    private var draft: Routine {
        Routine(
            id: id, name: trimmedName, focus: focus, exerciseIDs: exerciseIDs,
            prescriptions: prescriptions, kind: kind, holds: holds, pairs: pairs)
    }

    public var orderReason: String? {
        guard let proposal = orderProposal else { return nil }
        let names = list.exerciseNames
        let lifts = proposal.priorityIDs.compactMap { names[$0] }.joined(separator: ", ")
        return L10n.format(
            "{1}: strength priority. Earlier placement may help strength gains here (moderate evidence).",
            lifts
        )
    }

    public var proposedOrderRows: [RoutineExerciseRow] {
        let names = list.exerciseNames
        return (orderProposal?.proposed.exerciseIDs ?? []).map {
            RoutineExerciseRow(id: $0, name: names[$0] ?? "")
        }
    }

    public func reviewOrder() async {
        let snapshot = draft
        let proposal = await list.reviewOrder(snapshot, earlierWorkCanMove: earlierWorkCanMove)
        guard draft == snapshot, earlierWorkCanMove else { return }
        orderProposal = proposal
        orderMessage = proposal == nil ? L10n.text("No order change suggested for the current goal and routine.") : nil
    }

    public func declineOrder() {
        orderProposal = nil
        orderMessage = nil
        earlierWorkCanMove = false
    }

    /// Confirmation changes only the draft; the existing Save action persists it.
    public func applyOrder() {
        guard earlierWorkCanMove, let proposal = orderProposal, proposal.original == draft else {
            orderProposal = nil
            return
        }
        exerciseIDs = proposal.proposed.exerciseIDs
        reconcilePairs()
        appliedOrder = true
        orderProposal = nil
        orderMessage = L10n.text("Order applied to the draft. Save to keep it.")
    }

    init(list: RoutinesModel, routine: Routine?) {
        self.list = list
        original = routine
        isNew = routine == nil
        id = routine?.id ?? UUID()
        name = routine?.name ?? ""
        focus = routine?.focus
        prescriptions = routine?.prescriptions ?? []
        kind = routine?.kind
        holds = routine?.holds ?? []
        pairs = routine?.pairs ?? []
        // Exercises that no longer exist can't be shown or trained, so they leave the routine on save.
        let known = Set(list.catalog.map(\.id))
        exerciseIDs = routine?.exerciseIDs.filter { known.contains($0) } ?? []
    }

    // MARK: Screen state

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var title: String { isNew ? L10n.text("New routine") : L10n.text("Edit routine") }

    public var canSave: Bool { !trimmedName.isEmpty && !exerciseIDs.isEmpty }

    public var errorMessage: String? { list.errorMessage }

    public var exerciseRows: [RoutineExerciseRow] {
        let names = list.exerciseNames
        return exerciseIDs.map { RoutineExerciseRow(id: $0, name: names[$0] ?? "") }
    }

    /// Exercises not in the routine yet.
    public var exerciseChoices: [ExerciseChoice] {
        let added = Set(exerciseIDs)
        return Exercise.byDisplayName(list.catalog.filter { !added.contains($0.id) }).map(ExerciseChoice.init)
    }

    // MARK: Intents

    /// Refreshes the exercises on offer (some may have been created meanwhile).
    public func reloadCatalog() async { await list.load() }

    /// The form to create an exercise the picker did not find, named as typed in its search.
    public func newExercise(named name: String) -> NewExerciseModel {
        list.newExercise(named: name)
    }

    /// Adds an exercise just created with `newExercise(named:)` to the catalog and the routine.
    public func addCreated(_ exercise: Exercise) {
        list.didCreate(exercise)
        addExercise(id: exercise.id)
    }

    public func addExercise(id exerciseID: UUID) {
        guard !exerciseIDs.contains(exerciseID), list.catalog.contains(where: { $0.id == exerciseID }) else { return }
        declineOrder()
        exerciseIDs.append(exerciseID)
    }

    public func removeExercises(at offsets: IndexSet) {
        declineOrder()
        exerciseIDs = exerciseIDs.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        reconcilePairs()
    }

    /// Moves rows as a list's reorder does: `destination` is an offset in the list before the move.
    public func moveExercises(from source: IndexSet, to destination: Int) {
        guard source.allSatisfy({ exerciseIDs.indices.contains($0) }),
            (0...exerciseIDs.count).contains(destination)
        else { return }
        declineOrder()
        let moved = source.map { exerciseIDs[$0] }
        var remaining = exerciseIDs.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moved, at: destination - source.count(in: 0..<destination))
        exerciseIDs = remaining
        reconcilePairs()
    }

    public var pairChoices: [PairChoice] {
        guard list.pairContextKnown, kind == nil || kind == .strength, focus != .strength else { return [] }
        return zip(exerciseIDs, exerciseIDs.dropFirst()).compactMap { first, second in
            guard !pairs.contains(where: { $0.contains(first) || $0.contains(second) }),
                !holds.contains(where: { $0.exerciseID == first || $0.exerciseID == second }),
                let firstExercise = list.catalog.first(where: { $0.id == first }),
                let secondExercise = list.catalog.first(where: { $0.id == second }),
                list.pairSettings[first]?.isMainLift != true, list.pairSettings[second]?.isMainLift != true,
                resolvedFocus(first) != .strength, resolvedFocus(second) != .strength,
                PairedSets.eligible(firstExercise, secondExercise, priorities: list.pairPriorities)
            else { return nil }
            return PairChoice(
                first: first, second: second, title: "\(firstExercise.displayName) + \(secondExercise.displayName)",
                firstRest: normalRest(first),
                secondRest: normalRest(second))
        }
    }

    private func resolvedFocus(_ id: UUID) -> TrainingFocus? { list.pairSettings[id]?.focus ?? focus }

    private func normalRest(_ id: UUID) -> Int {
        prescriptions.first { $0.exerciseID == id }?.restSeconds
            ?? FocusPrescription.for(resolvedFocus(id) ?? .hypertrophy).defaultRestSeconds
    }

    private func workingCount(_ id: UUID) -> Int {
        guard let exercise = list.catalog.first(where: { $0.id == id }) else { return 0 }
        return ProgressionTargets.settings(
            for: exercise, stored: list.pairSettings[id], focus: resolvedFocus(id),
            prescription: prescriptions.first { $0.exerciseID == id }?.scheme
        ).scheme.sets
    }

    public var pairRows: [PairRow] {
        pairs.map { pair in
            PairRow.make(
                pair, names: list.exerciseNames,
                firstCount: workingCount(pair.first),
                secondCount: workingCount(pair.second))
        }
    }

    public func pair(_ choice: PairChoice, confirmed: Bool) {
        guard confirmed, pairChoices.contains(where: { $0.id == choice.id && $0.second == choice.second }) else {
            return
        }
        pairs.append(
            ExercisePair(
                first: choice.first, second: choice.second,
                roundSeconds: max(choice.firstRest, choice.secondRest),
                firstRecoverySeconds: choice.firstRest, secondRecoverySeconds: choice.secondRest))
    }

    public func updatePair(_ pair: ExercisePair) {
        guard pair.isValid, let index = pairs.firstIndex(where: { $0.id == pair.id }),
            pairs[index].first == pair.first, pairs[index].second == pair.second
        else { return }
        pairs[index] = pair
    }

    public func unpair(_ id: UUID) { pairs.removeAll { $0.id == id } }

    private func reconcilePairs() {
        pairs = pairs.filter { ExercisePair.valid([$0], in: exerciseIDs) }
    }

    /// Saves the routine. Returns true when the screen can close.
    public func save() async -> Bool {
        guard canSave else { return false }
        if appliedOrder, let original {
            switch await list.checkCurrent(original) {
            case .current: break
            case .changed:
                orderMessage = L10n.text("The routine changed elsewhere. Reopen it before saving this order.")
                return false
            case .unavailable:
                orderMessage = L10n.text("Could not load your routines.")
                return false
            case .cancelled: return false
            }
        }
        return await list.save(draft)
    }
}
