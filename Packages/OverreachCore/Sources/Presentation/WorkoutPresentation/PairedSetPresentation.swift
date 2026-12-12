import Analytics

import Domain

import Foundation

import PresentationKit

public struct PairChoice: Identifiable {
    public var id: UUID { first }
    public let first: UUID
    public let second: UUID
    public let title: String
    public let firstRest: Int
    public let secondRest: Int
    public var reasons: [EvidenceReference] { PairedSets.evidence }
}
public struct PairRow: Identifiable {
    public var id: UUID { pair.id }
    public let pair: ExercisePair
    public let title: String
    public let estimate: String

    static func make(_ pair: ExercisePair, names: [UUID: String], firstCount: Int, secondCount: Int) -> Self {
        let duration = PairedSets.duration(pair, firstCount: firstCount, secondCount: secondCount)
        let format = Format()
        let estimate = L10n.format(
            "Paired work: {1}–{2}. Possible saving: 0–{3}. Setup, queues and warm-ups excluded; no saving guaranteed.",
            format.minutesAndSeconds(duration.paired.lowerBound), format.minutesAndSeconds(duration.paired.upperBound),
            format.minutesAndSeconds(duration.possibleSaving.upperBound)
        )
        return Self(pair: pair, title: "\(names[pair.first] ?? "") + \(names[pair.second] ?? "")", estimate: estimate)
    }
}
public enum PairingText {
    public static let removed = L10n.text(
        "A pair was removed because its members, order or training role changed. Each exercise uses its normal rest."
    )
    public static let guidance = L10n.text(
        "Optional time efficiency (moderate evidence). Accessory eligibility and rest defaults are "
            + "heuristics. Keep priority heavy and power work separate."
    )
    public static let effort = L10n.text(
        "Enter muscular effort for each set, not breathlessness or whole-session effort. Pairing alone "
            + "does not change targets or add recovery days."
    )
    public static let rest = L10n.text(
        "Recovery starts with each exercise's normal rest. The timer protects that time before it "
            + "repeats. Skip or adjust the timer to override it."
    )
    public static let fallback = L10n.text(
        "Unpair if equipment is unavailable. Moving members apart also unpairs them; completed sets and "
            + "entered values stay."
    )
}
extension WorkoutModel {
    public var pairChoices: [PairChoice] {
        zip(exercises, exercises.dropFirst()).compactMap { first, second in
            guard !pairs.contains(where: { $0.contains(first.exercise.id) || $0.contains(second.exercise.id) }),
                first.focus != .strength, second.focus != .strength,
                first.appliedSettings?.isMainLift != true, second.appliedSettings?.isMainLift != true,
                !first.usesDuration, !second.usesDuration,
                PairedSets.eligible(first.exercise, second.exercise, priorities: priorityStrengthLifts)
            else { return nil }
            return PairChoice(
                first: first.exercise.id, second: second.exercise.id,
                title: "\(first.name) + \(second.name)",
                firstRest: normalRest(first), secondRest: normalRest(second))
        }
    }

    private func normalRest(_ exercise: DraftExercise) -> Int {
        exercise.prescribedRestSeconds
            ?? FocusPrescription.for(exercise.focus ?? .hypertrophy).defaultRestSeconds
    }

    public var pairRows: [PairRow] {
        let names = Dictionary(exercises.map { ($0.exercise.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return pairs.map { pair in
            let firstExercise = exercises.first { $0.exercise.id == pair.first }?.workingSets.count ?? 0
            let secondExercise = exercises.first { $0.exercise.id == pair.second }?.workingSets.count ?? 0
            return PairRow.make(pair, names: names, firstCount: firstExercise, secondCount: secondExercise)
        }
    }

    public func pair(_ choice: PairChoice, confirmed: Bool) {
        guard confirmed, !isSavingSession,
            pairChoices.contains(where: { $0.id == choice.id && $0.second == choice.second })
        else { return }
        let pair = ExercisePair(first: choice.first, second: choice.second,
                                roundSeconds: max(choice.firstRest, choice.secondRest),
                                firstRecoverySeconds: choice.firstRest, secondRecoverySeconds: choice.secondRest)
        pairs.append(pair)
        refreshPairRest(pair)
    }

    public func updatePair(_ pair: ExercisePair) {
        guard !isSavingSession, pair.isValid, let index = pairs.firstIndex(where: { $0.id == pair.id }),
            pairs[index].first == pair.first, pairs[index].second == pair.second
        else { return }
        pairs[index] = pair
        refreshPairRest(pair)
    }

    public func unpair(_ id: UUID) {
        guard !isSavingSession else { return }
        pairs.removeAll { $0.id == id }
        rest.stop()
    }

    func reconcilePairs() {
        let order = exercises.map { $0.exercise.id }
        let valid = pairs.filter { pair in
            guard ExercisePair.valid([pair], in: order),
                  let first = exercises.first(where: { $0.exercise.id == pair.first }),
                  let second = exercises.first(where: { $0.exercise.id == pair.second }) else { return false }
            return first.focus != .strength && second.focus != .strength
                && first.appliedSettings?.isMainLift != true && second.appliedSettings?.isMainLift != true
                && PairedSets.eligible(first.exercise, second.exercise, priorities: priorityStrengthLifts)
        }
        if valid != pairs {
            pairNotice = PairingText.removed
            pairs = valid
            rest.stop()
        }
    }

    public struct PairNextSet {
        public let exerciseID: UUID
        public let setID: UUID
        public let title: String
        public let exerciseIndex: Int
        public let setIndex: Int
        public let number: Int
    }

    private struct PendingPairSet {
        let step: PairedSets.Step
        let exercise: DraftExercise
        let set: DraftSet
    }

    private func next(in pair: ExercisePair) -> PendingPairSet? {
        guard let firstExercise = exercises.first(where: { $0.exercise.id == pair.first }),
            let secondExercise = exercises.first(where: { $0.exercise.id == pair.second })
        else { return nil }
        // Warm-ups stay serial. Complete or explicitly skip them before the paired working queue.
        for exercise in [firstExercise, secondExercise] {
            if let warmUp = exercise.sets.first(where: { $0.isWarmUp && !$0.isDone && $0.isSkipped != true }) {
                return PendingPairSet(step: .init(exerciseID: exercise.exercise.id, setIndex: 0, round: 0),
                                      exercise: exercise, set: warmUp)
            }
        }
        let steps = PairedSets.order(
            pair, firstCount: firstExercise.workingSets.count, secondCount: secondExercise.workingSets.count)
        for step in steps {
            let exercise = step.exerciseID == pair.first ? firstExercise : secondExercise
            let set = exercise.workingSets[step.setIndex]
            if !set.isDone, set.isSkipped != true { return PendingPairSet(step: step, exercise: exercise, set: set) }
        }
        return nil
    }

    public func nextPairedSet(_ pairID: UUID) -> PairNextSet? {
        guard let pair = pairs.first(where: { $0.id == pairID }), let pending = next(in: pair) else {
            return nil
        }
        let exercise = pending.exercise
        let set = pending.set
        let title =
            pending.step.round == 0
            ? L10n.format("Warm-up: {1}", exercise.name)
            : L10n.format("Round {1}: {2}", pending.step.round, exercise.name)
        guard let exerciseIndex = exercises.firstIndex(where: { $0.id == exercise.id }),
            let setIndex = exercise.sets.firstIndex(where: { $0.id == set.id })
        else { return nil }
        return PairNextSet(
            exerciseID: exercise.id, setID: set.id, title: title,
            exerciseIndex: exerciseIndex, setIndex: setIndex, number: exercise.number(of: set.id))
    }

    public func skipPairedSet(_ pairID: UUID) {
        guard !isSavingSession, let next = nextPairedSet(pairID),
            let index = exercises.firstIndex(where: { $0.id == next.exerciseID }),
            let setIndex = exercises[index].sets.firstIndex(where: { $0.id == next.setID })
        else { return }
        exercises[index].sets[setIndex].isSkipped = true
        if let pair = pairs.first(where: { $0.id == pairID }) { refreshPairRest(pair) }
    }

    public func undoPairSkips(_ pairID: UUID) {
        guard !isSavingSession, let pair = pairs.first(where: { $0.id == pairID }) else { return }
        for index in exercises.indices where pair.contains(exercises[index].exercise.id) {
            for set in exercises[index].sets.indices { exercises[index].sets[set].isSkipped = nil }
        }
        refreshPairRest(pair)
    }

    func pairedSetsChanged(in exerciseID: UUID) {
        guard let exercise = exercises.first(where: { $0.id == exerciseID }),
              let pair = pairs.first(where: { $0.contains(exercise.exercise.id) }) else { return }
        refreshPairRest(pair)
    }

    func refreshPairRest(_ pair: ExercisePair) {
        let completed = exercises.filter { pair.contains($0.exercise.id) }.flatMap { exercise in
            exercise.workingSets.filter(\.isDone).map { (exercise: exercise, set: $0) }
        }.max { ($0.set.completionOrder ?? 0) < ($1.set.completionOrder ?? 0) }
        guard let completed else { rest.stop(); return }
        _ = startPairRest(after: completed.set.id, in: completed.exercise)
    }

    func startPairRest(after setID: UUID, in exercise: DraftExercise) -> Bool {
        guard let pair = pairs.first(where: { $0.contains(exercise.exercise.id) }) else { return false }
        guard let pending = next(in: pair), !pending.set.isWarmUp else {
            rest.stop()
            return true
        }
        let nextExercise = pending.exercise
        let done = nextExercise.workingSets.filter(\.isDone)
        let last = done.compactMap(\.completedAt).max()
        let sinceNext = last.map { clock().timeIntervalSince($0) } ?? (done.isEmpty ? nil : 0)
        let previousTime = exercise.sets.first { $0.id == setID }?.completedAt ?? clock()
        let seconds = PairedSets.pause(
            pair, previous: exercise.exercise.id, next: pending.step.exerciseID,
            elapsedSinceNext: sinceNext,
            elapsedSincePrevious: clock().timeIntervalSince(previousTime))
        let suggestion = L10n.format(
            "Next: {1}. Pair rest and same-exercise recovery: {2}",
            nextExercise.name, Format().minutesAndSeconds(seconds))
        rest.startPair(
            after: setID, of: exercise, seconds: seconds, suggestion: suggestion, nextName: nextExercise.name)
        return true
    }
}
