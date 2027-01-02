import Analytics
import Domain
import Foundation
import PresentationKit

/// A set being logged. Prefilled from the progression target; `isDone` marks it as performed.
public struct DraftSet: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var weightKg: Double?
    public var reps: Int?
    public var rpe: Double?
    public var durationSeconds: Double? {
        didSet { if durationSeconds != oldValue && !isDone { hasManualTarget = true } }
    }
    public var distanceMeters: Double? {
        didSet { if distanceMeters != oldValue && !isDone { hasManualTarget = true } }
    }
    public var isDone: Bool
    /// A suggested warm-up set: saved as a warm-up, so it never counts for progress or volume.
    public let isWarmUp: Bool
    public var isSkipped: Bool?
    public var differentExecutionStandard: Bool?
    public var isDropSet: Bool?
    var completedAt: Date?
    var prescriptionIndex: Int?
    var completionOrder: Int?
    var effortWasEntered: Bool?
    var effortAdjustedTarget: PlannedSet?
    var dismissedAdjustmentSource: UUID?
    var adjustmentReason: String?
    var automaticTarget: PlannedSet?
    var automaticIncrease: Bool?
    var hasManualTarget: Bool?

    public mutating func editWeight(_ value: Double?) {
        guard weightKg != value else { return }
        weightKg = value
        if !isDone { hasManualTarget = true }
    }

    public mutating func editReps(_ value: Int?) {
        guard reps != value else { return }
        reps = value
        if !isDone { hasManualTarget = true }
    }

    public init(
        id: UUID = UUID(), weightKg: Double?, reps: Int?, rpe: Double? = nil, isDone: Bool = false,
        isWarmUp: Bool = false, durationSeconds: Double? = nil, distanceMeters: Double? = nil
    ) {
        self.id = id
        self.weightKg = weightKg
        self.reps = reps
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.rpe = rpe
        self.isDone = isDone
        self.isWarmUp = isWarmUp
    }
}

/// An exercise in the session being logged, with the engine's target and status for context.
public struct DraftExercise: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public let exercise: Exercise
    public var target: ExerciseTarget
    public var status: ExerciseStatus
    public var sets: [DraftSet]
    /// Focus used for this exercise (declared, from the session, or inferred from its recent sets).
    public var focus: TrainingFocus?
    public var isFocusInferred: Bool
    /// Suggested rest between working sets for the focus, in seconds.
    public var restSeconds: ClosedRange<Int>
    var prescribedRestSeconds: Int?
    /// Stored settings behind the target (`nil` = defaults), to notice when they change.
    var appliedSettings: ProgressionSettings?
    /// Scheme behind the target, for the numbers in its explanation.
    var scheme: ProgressionScheme
    /// The athlete's notes on this exercise (pain, technique, machine settings). Saved trimmed; empty = none.
    public var notes = ""
    /// Warm-up sets suggested for today's target, whether or not they were added.
    var warmUpPlan: [WarmUpSet] = []
    /// Its muscles were already worked earlier in the session, so the warm-up is shorter.
    var isPrimed = false
    /// The numbers behind the status, to explain it.
    var stallFacts: StallFacts?
    /// How effort is shown in the target and its reasons.
    var effortScale = EffortScale.rpe
    /// Sets and reps come from the routine (a plan's prescription), not from the exercise's own settings.
    public var isPrescribedByRoutine = false
    /// Progressions offered after the first logged session; optional so drafts saved before them still load.
    var firstProgressionChoices: [FirstProgression.Choice]?
    var setsBeforeProgressionChoice: [DraftSet]?
    /// The working sets of the latest saved session with this exercise; optional so older drafts still load.
    var lastTime: LastTimeSets?
    /// A non-nil value records that the athlete changed the target to fit their equipment.
    var unavailableSetIndices: [Int]?
    var differentEquipment: Bool?
    var isReducedDay: Bool?
    var isVolumeTrialIncrease: Bool?
    var isVolumeTrialReduction: Bool?

    public var technique: ExerciseTechnique? { ExerciseTechnique.forExercise(exercise) }

    public var usesNonComparableWeight: Bool { differentEquipment == true }

    public var canUseNonComparableWeight: Bool {
        exercise.equipment == .machine || exercise.equipment == .cable
    }

    public var canAdjustLoad: Bool {
        target.sets.enumerated().contains { index, set in
            set.weightKg != nil && !isCompletedWorkingSet(at: index)
        }
    }

    func isCompletedWorkingSet(at index: Int) -> Bool {
        workingSet(forPrescriptionAt: index)?.isDone == true
    }

    private func workingSet(forPrescriptionAt index: Int) -> DraftSet? {
        let working = workingSets
        if working.contains(where: { $0.prescriptionIndex != nil }) {
            return working.first { $0.prescriptionIndex == index }
        }
        return index < working.count ? working[index] : nil
    }

    var recordedEquipmentTarget: RecordedExerciseTarget? {
        guard let unavailableSetIndices else { return nil }
        return RecordedExerciseTarget(
            sets: target.sets.map { .init(weightKg: $0.weightKg, reps: $0.reps, targetRPE: $0.targetRPE) },
            unavailableSetIndices: unavailableSetIndices, differentEquipment: differentEquipment ?? false
        )
    }

    var effectiveTarget: ExerciseTarget {
        let sets = target.sets.enumerated().map { index, target in
            workingSet(forPrescriptionAt: index)?.effortAdjustedTarget ?? target
        }
        return ExerciseTarget(sets: sets, reasons: target.reasons)
    }

    var recordedStrengthTarget: RecordedExerciseTarget? {
        guard !target.sets.isEmpty, workingSets.contains(where: { $0.prescriptionIndex != nil }) else { return nil }
        let effective = effectiveTarget
        var recorded = RecordedExerciseTarget(
            sets: effective.sets.map(\.recorded), unavailableSetIndices: unavailableSetIndices ?? [],
            differentEquipment: differentEquipment ?? false
        )
        recorded.performedSetIDs = Dictionary(workingSets.compactMap { set in
            guard set.isDone, let index = set.prescriptionIndex else { return nil }
            return (index, set.id)
        }, uniquingKeysWith: { first, _ in first })
        recorded.startingSets = effective.sets == target.sets ? nil : target.sets.map(\.recorded)
        recorded.isReducedDay = isReducedDay
        recorded.isVolumeTrialIncrease = isVolumeTrialIncrease
        recorded.isVolumeTrialReduction = isVolumeTrialReduction
        return recorded
    }

    /// Keep a completed set's original prescription and update prefilled values in untouched fields.
    mutating func applyEquipmentTarget(_ replacement: ExerciseTarget, confirmsLoad: Bool = false) {
        let original = target.sets
        let workingIndices = sets.indices.filter { !sets[$0].isWarmUp }
        let hasStablePositions = workingIndices.contains { sets[$0].prescriptionIndex != nil }
        var unavailable = Set(unavailableSetIndices ?? [])
        var updated = original
        for index in original.indices {
            let previous = original[index]
            let candidate = index < replacement.sets.count ? replacement.sets[index] : previous
            let position = hasStablePositions ? workingIndices.first { sets[$0].prescriptionIndex == index }
                : (index < workingIndices.count ? workingIndices[index] : nil)
            if let position {
                if sets[position].isDone {
                    updated[index] = previous
                    if (sets[position].weightKg ?? 0) < (previous.weightKg ?? 0) - 0.001 {
                        unavailable.insert(index)
                    }
                    continue
                }
                let active = sets[position].effortAdjustedTarget ?? previous
                if sets[position].weightKg == active.weightKg { sets[position].weightKg = candidate.weightKg }
                if sets[position].reps == active.reps { sets[position].reps = candidate.reps }
                sets[position].effortAdjustedTarget = nil
                sets[position].dismissedAdjustmentSource = nil
                sets[position].adjustmentReason = nil
                if confirmsLoad { sets[position].hasManualTarget = true }
            }
            updated[index] = candidate
            if confirmsLoad || candidate.weightKg != previous.weightKg {
                unavailable.remove(index)
            } else {
                unavailable.insert(index)
            }
        }
        target = ExerciseTarget(sets: updated, reasons: replacement.reasons)
        unavailableSetIndices = unavailable.sorted()
        firstProgressionChoices = nil
    }

    /// 1-based position of a set among the sets of its kind (warm-ups and working sets are numbered apart).
    public func number(of setID: DraftSet.ID) -> Int {
        guard let set = sets.first(where: { $0.id == setID }) else { return 1 }
        return (sets.filter { $0.isWarmUp == set.isWarmUp }.firstIndex { $0.id == setID } ?? 0) + 1
    }

    /// The sets that count: everything except warm-ups.
    public var workingSets: [DraftSet] { sets.filter { !$0.isWarmUp } }

    public var isComplete: Bool {
        !sets.isEmpty && sets.allSatisfy { $0.isDone || $0.isSkipped == true }
    }

    /// One line for the compact card shown while the exercise is dragged to a new place.
    public var collapsedSummary: String { L10n.format("Sets: {1}", workingSets.count) }

    /// Whether the suggested warm-up can be added whole: there is one and no warm-up set was logged yet.
    public var canAddWarmUp: Bool { !warmUpPlan.isEmpty && !sets.contains(where: \.isWarmUp) }

    /// Label of the warm-up button under the sets: the suggested warm-up first, then one set at a time.
    public var addWarmUpTitle: String {
        canAddWarmUp
            ? L10n.text("Add suggested warm-up")
            : L10n.text("Add warm-up set")
    }

    /// One more warm-up set, placed after the last warm-up so working sets stay together. It copies the last
    /// warm-up, or the first suggested one, or the first working set when nothing is suggested (bodyweight).
    mutating func addWarmUpSet() {
        let lastWarmUp = sets.lastIndex(where: \.isWarmUp)
        let template = lastWarmUp.map { (weightKg: sets[$0].weightKg, reps: sets[$0].reps) }
            ?? warmUpPlan.first.map { (weightKg: Optional($0.weightKg), reps: Optional($0.reps)) }
            ?? workingSets.first.map { (weightKg: $0.weightKg, reps: $0.reps) }
        sets.insert(
            DraftSet(weightKg: template?.weightKg, reps: template?.reps, isWarmUp: true),
            at: lastWarmUp.map { $0 + 1 } ?? 0
        )
    }

    /// Whether "Use last time's values" would change an open working set.
    public var canUseLastTime: Bool { !setsToFillFromLastTime().isEmpty }

    /// Copies weight and reps of last time's sets, by position, into the working sets not yet done. Effort stays
    /// as entered: it describes today's set, not a previous one.
    mutating func useLastTime() {
        guard let lastTime else { return }
        for (index, id) in setsToFillFromLastTime() {
            guard let position = sets.firstIndex(where: { $0.id == id }) else { continue }
            sets[position].editWeight(lastTime.sets[index].weightKg)
            sets[position].editReps(lastTime.sets[index].reps)
        }
    }

    /// Open working sets whose values differ from the set in the same position last time.
    private func setsToFillFromLastTime() -> [(index: Int, id: DraftSet.ID)] {
        guard let lastTime else { return [] }
        return workingSets.enumerated().compactMap { index, set in
            guard !set.isDone, index < lastTime.sets.count else { return nil }
            let last = lastTime.sets[index]
            return set.weightKg != last.weightKg || set.reps != last.reps ? (index, set.id) : nil
        }
    }
}

/// What the logger shows about an exercise's target: one-line summary plus the reasons behind it.
public struct EquipmentTargetPreview: Hashable, Sendable {
    public let sets: String
    public let changesDemand: Bool
}

public struct TargetSummary: Hashable, Sendable {
    /// "Target: 62.5 kg × 8/8/8 @ RPE 8"
    public var targetLine: String
    /// "Hypertrophy (detected) · rest 1:30–2:00"
    public let focusLine: String
    /// "Last time (12 Nov): 60 kg × 8/8/7 @ RPE 8", or a clear empty state without saved sets.
    public let lastTimeLine: String
    /// "Progressing", "Stalled", …; `nil` without enough history.
    public let status: String?
    public let isStalled: Bool
    /// Why the status is what it is, with the numbers and the evidence level; `nil` without enough history.
    public let statusExplanation: String?
    /// What to do today and why, with its evidence level, e.g.
    /// "Today: go up to 62.5 kg. Last time you completed every rep. (strong evidence)".
    public let reasons: [String]
    /// Ordered suggestions when stalled, numbered: "1. Use smaller jumps (1.25 kg). (moderate evidence)".
    public let stallSuggestions: [String]
    /// "Learn more" about the reasons and suggestions above (ADR-0030); often empty.
    public let readings: [Reading]
}
