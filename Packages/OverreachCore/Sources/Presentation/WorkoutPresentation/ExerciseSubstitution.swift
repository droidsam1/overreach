import Analytics
import Domain
import Foundation
import PresentationKit

public struct SubstitutionChoice: Identifiable {
    public let exercise: Exercise
    public let tier: SubstitutionTier
    public let explanation: String
    public var id: UUID { exercise.id }
}

public enum SubstitutionTier: Int, CaseIterable {
    case keepsGoal, variation, other

    public var title: String {
        switch self {
        case .keepsGoal: L10n.text("Keeps today's goal")
        case .variation: L10n.text("Variations")
        case .other: L10n.text("All other exercises")
        }
    }
}

public struct SubstitutionPreview {
    public let original: DraftExercise
    public let replacement: DraftExercise
    public let basis: String
    public let explanation: String
    public var maximumRPE: Double?
    public var loadLimitKg: Double?
    public var isAssisted: Bool

    public func permitsLoad(kg: Double) -> Bool {
        guard kg.isFinite, kg >= 0 else { return false }
        guard let loadLimitKg else { return true }
        return isAssisted ? kg >= loadLimitKg : kg <= loadLimitKg
    }
}

extension WorkoutModel {
    public func substitutionChoices(
        for original: DraftExercise, query: String, focus: TrainingFocus?, feasible: Bool,
        restricted: Set<UUID> = []
    ) -> [SubstitutionChoice] {
        Exercise.byDisplayName(SearchText.filter(catalog, by: query))
            .filter { $0.id != original.exercise.id && !restricted.contains($0.id) }
            .map { candidate in
                let result = ExerciseSubstitution.assess(
                    original: original.exercise, substitute: candidate,
                    confirmedFocus: priorityStrengthLifts.contains(original.exercise.id) ? .strength : focus,
                    feasibleDose: feasible && permitsSubstitutionDose(original)
                        && (substitutionRPECap ?? 9) >= 7
                )
                let explanation: String
                if let review = result.review {
                    let detail: String
                    switch review {
                    case .benchPushUp:
                        detail = result.tier == .keepsGoal
                            ? L10n.text(
                                "Trains chest and triceps. Chest growth goal retained with suitable difficulty."
                            )
                            : L10n.text(
                                "Trains chest and triceps. Changes the barbell strength goal."
                            )
                    case .squatLegPress:
                        detail = L10n.text("Trains knee extensors. Back support changes trunk demand and hip emphasis.")
                    case .rdlDumbbell:
                        detail = L10n.text("Trains hamstrings and glutes. Grip and available load can limit the hinge.")
                    case .cableInclineRow:
                        detail = L10n.text(
                            "Trains the upper back. Chest support and gravity change stability and loading."
                        )
                    case .curlIncline:
                        detail = L10n.text("Trains elbow flexors. Shoulder position changes muscle length and loading.")
                    }
                    let qualifier = result.tier == .keepsGoal
                        ? "" : " " + L10n.text("Goal preservation is unconfirmed.")
                    explanation = detail + qualifier
                } else if result.tier == .other {
                    explanation = L10n.text("Goal preservation is unconfirmed.")
                } else if result.changesEmphasis {
                    explanation = L10n.text("Changes primary muscle emphasis. Goal preservation is unconfirmed.")
                } else {
                    explanation = L10n.text("Muscle overlap does not preserve exercise-specific strength or technique.")
                }
                return SubstitutionChoice(
                    exercise: candidate, tier: SubstitutionTier(rawValue: result.tier.rawValue) ?? .other,
                    explanation: explanation + " (" + result.evidence.level.displayName + ")"
                )
            }
    }

    var substitutionRPECap: Double? {
        [rotationRPECap, sessionDose.deload?.maximumRPE, cycleOption == .byEffort ? Self.byEffortRPE : nil]
            .compactMap { $0 }.min()
    }

    func permitsSubstitutionDose(_ original: DraftExercise) -> Bool {
        original.performanceProfile == nil && !original.target.sets.isEmpty && original.target.sets.allSatisfy {
            (5...30).contains($0.reps)
        }
    }
}

extension SubstitutionChoice {
    public var details: String {
        exercise.substitutionSummary
    }
}

extension Array where Element == SubstitutionChoice {
    public func inTier(_ tier: SubstitutionTier) -> [SubstitutionChoice] { filter { $0.tier == tier } }
}

extension SubstitutionPreview {
    public static func parsedLoad(_ text: String, unit: WeightUnit) -> Double? {
        let separator = Locale.current.decimalSeparator ?? "."
        let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: separator, with: ".")
            .replacingOccurrences(of: "٫", with: ".")
        guard input.range(of: #"^[0-9]+([.,][0-9]+)?$"#, options: .regularExpression) != nil,
              let value = Double(input.replacingOccurrences(of: ",", with: ".")),
              let kg = unit.kilograms(from: value), kg.isFinite, kg >= 0 else { return nil }
        return kg
    }

    public func startingLoad(unit: WeightUnit, locale: Locale = .current) -> String {
        guard let weight = unit.value(fromKilograms: replacement.workingSets.first?.weightKg) else { return "" }
        let limit = unit.value(fromKilograms: loadLimitKg)
        let bounded = limit.map { isAssisted ? max(weight, $0) : min(weight, $0) } ?? weight
        let scaled = bounded * 10_000
        let rounded = (limit == nil ? scaled.rounded() : (isAssisted ? ceil(scaled) : floor(scaled))) / 10_000
        let text = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), rounded)
        return text.replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
    }

    public func canApply(load: String, difficulty: String, unit: WeightUnit = .kilograms) -> Bool {
        if replacement.exercise.equipment == .bodyweight {
            return !difficulty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard let kg = Self.parsedLoad(load, unit: unit) else { return false }
        return permitsLoad(kg: kg)
    }
}

extension SubstitutionPreview {
    public func edited(load: String, unit: WeightUnit, reps: Int, rpe: Double) -> SubstitutionPreview {
        var edited = replacement
        let timed = replacement.usesDuration
        let weight = edited.exercise.equipment == .bodyweight ? nil
            : Self.parsedLoad(load, unit: unit)
        for index in edited.target.sets.indices {
            edited.target.sets[index].weightKg = weight
            edited.target.sets[index].reps = max(1, min(30, reps))
            edited.target.sets[index].targetRPE = min(max(5, min(9, rpe)), maximumRPE ?? 9)
        }
        for index in edited.sets.indices {
            edited.sets[index].weightKg = weight
            if !timed { edited.sets[index].reps = max(1, min(30, reps)) }
        }
        let explanation = reps < 5 || min(rpe, maximumRPE ?? 9) < 7
            ? L10n.text("Goal preservation is unconfirmed.") : explanation
        return SubstitutionPreview(original: original, replacement: edited, basis: basis,
                                   explanation: explanation, maximumRPE: maximumRPE,
                                   loadLimitKg: loadLimitKg, isAssisted: isAssisted)
    }

    public var startingReps: Int { replacement.workingSets.first?.reps ?? 8 }
    public var startingRPE: Double { replacement.target.sets.first?.targetRPE ?? 7 }
}

extension DraftExercise {
    mutating func prepareSubstitution(
        original: DraftExercise, count: Int, comparable: Bool, carriesIntent: Bool, maximumRPE: Double?
    ) {
        let source = original.target.sets.enumerated().compactMap { index, target in
            carriesIntent && !original.isCompletedWorkingSet(at: index) ? target : nil
        }
        var targets = ExerciseSubstitution.startingTarget(
            original: source, own: target.sets, count: count,
            comparableHistory: comparable, bodyweight: exercise.equipment == .bodyweight
        ).sets
        for index in targets.indices {
            targets[index].targetRPE = min(targets[index].targetRPE, maximumRPE ?? 9)
        }
        let timedTemplate = self.usesDuration ? self.sets.first : nil
        self.target = ExerciseTarget(sets: targets, reasons: comparable ? [.equipmentAdjusted] : [.noHistory])
        self.sets = targets.enumerated().map { index, target in
            var set = DraftSet(weightKg: target.weightKg, reps: target.reps)
            set.prescriptionIndex = index
            return set
        }
        if let template = timedTemplate {
            self.target = ExerciseTarget(sets: [], reasons: [.noHistory])
            self.sets = (0..<count).map { _ in
                DraftSet(weightKg: template.weightKg, reps: nil, durationSeconds: template.durationSeconds,
                         distanceMeters: template.distanceMeters)
            }
        }
        self.firstProgressionChoices = nil
        self.warmUpPlan = []
        self.isPrescribedByRoutine = false
        self.unavailableSetIndices = []
    }
}

extension Exercise {
    public var substitutionSummary: String {
        let muscles = MuscleGroup.allCases.filter(primaryMuscles.contains).map(\.displayName)
        return (muscles + [equipment.displayName]).joined(separator: " · ")
    }
}
