import Analytics
import Domain
import Foundation
import PresentationKit

// Plain-language descriptions of engine output for the logger. Every line names its evidence level.

/// The numbers a reason refers to: today's target and the scheme behind it.
struct ReasonContext {
    let exercise: Exercise
    let target: ExerciseTarget
    let scheme: ProgressionScheme
    let format: Format
    var effortScale = EffortScale.rpe

    /// "75 kg", or "–" without a load (no history yet).
    var weight: String { target.sets.first?.weightKg.map { format.weight($0) } ?? "–" }

    /// "9" when every set has the same reps, otherwise "10/10/9".
    var reps: String {
        let reps = target.sets.map(\.reps)
        guard let first = reps.first else { return "–" }
        return reps.allSatisfy { $0 == first } ? String(first) : reps.map(String.init).joined(separator: "/")
    }

    var rpe: Double { target.sets.first?.targetRPE ?? scheme.targetRPE }

    /// The rep range of a double progression.
    var range: ClosedRange<Int>? {
        guard case let .doubleProgression(_, minReps, maxReps, _) = scheme else { return nil }
        return min(minReps, maxReps)...max(minReps, maxReps)
    }

    var isAssisted: Bool { exercise.effectiveProgressionProfile == .assistedBodyweight }

    /// `false` when the exercise has no load increment, so the target cannot add weight.
    var canAddLoad: Bool { !target.reasons.contains(.noLoadIncrementAvailable) }
}

extension ReasonContext {
    func topOfRangeReached(_ reps: Int) -> String {
        guard canAddLoad else { return L10n.format("Last time every set reached {1} reps.", reps) }
        if isAssisted {
            return L10n.format(
                "Today: lower the help to {1} and start again at {2} reps. Last time every set reached {3}.",
                weight, self.reps, reps
            )
        }
        return L10n.format(
            "Today: go up to {1} and start again at {2} reps. Last time every set reached {3}.", weight, self.reps, reps
        )
    }

    func addRepsBeforeLoad() -> String {
        guard let range else { return L10n.format("Today: try {1} reps with {2}.", reps, weight) }
        return L10n.format(
            "Today: try {1} reps with {2}. At {3} reps on every set, "
                + "increase the weight if the available step is manageable.",
            reps, weight, range.upperBound
        )
    }

    func belowRangeTwice() -> String {
        let minimum = range?.lowerBound ?? target.sets.first?.reps ?? 0
        if isAssisted {
            return L10n.format(
                "Today: raise the help to {1} and aim for {2} reps. The last two times, some sets fell short of {3}.",
                weight, reps, minimum
            )
        }
        return L10n.format(
            "Today: drop to {1} and aim for {2} reps. The last two times, some sets fell short of {3} with the "
                + "previous weight.",
            weight, reps, minimum
        )
    }

    func plannedWeek(week: Int, sets: Int, offset: Double) -> String {
        let effort = offset == 0 ? L10n.text("the usual effort")
            : offset < 0 ? L10n.format("{1} RPE easier", format.number(-offset, maxFractionDigits: 1))
            : L10n.format("{1} RPE harder", format.number(offset, maxFractionDigits: 1))
        return L10n.format("Week {1} of your plan: {2} working sets at {3}.", week, sets, effort)
    }

    /// Without a load reduction the exercise is assisted: its assistance stays.
    func deloadWeek(sets: Int, reduction: Double, maximumRPE: Double) -> String {
        let effort = effortScale.text(rpe: maximumRPE, format: format)
        guard reduction > 0 else {
            return L10n.format(
                "Deload week: {1} working sets and {2} at most, with the same assistance, to shed fatigue.",
                sets, effort
            )
        }
        return L10n.format(
            "Deload week: {1} working sets, about {2} less load and {3} at most, to shed fatigue.",
            sets, format.number(reduction * 100, maxFractionDigits: 0) + " %", effort
        )
    }

    func reset(sessions: Int, highEffort: Bool) -> String {
        if isAssisted {
            return highEffort
                ? L10n.format(
                    "Today: raise the help to {1} after {2} sessions in a row with high effort or missing reps.",
                    weight, sessions
                )
                : L10n.format(
                    "Today: raise the help to {1} after {2} sessions in a row with missing reps.", weight, sessions
                )
        }
        if highEffort {
            return L10n.format(
                "Today: drop to {1}, about {2} less, after {3} sessions in a row with high effort or missing reps. "
                    + "Build back up from there.",
                weight, "10 %", sessions
            )
        }
        return L10n.format(
            "Today: drop to {1}, about {2} less, after {3} sessions in a row with missing reps. Build back up "
                + "from there.",
            weight, "10 %", sessions
        )
    }

    func allRepsCompleted() -> String {
        guard canAddLoad else { return L10n.text("Last time you completed every rep.") }
        if isAssisted {
            return L10n.format("Today: lower the help to {1}. Last time you completed every rep.", weight)
        }
        return L10n.format("Today: go up to {1}. Last time you completed every rep.", weight)
    }
}

extension ProgressionReason {
    private var equipmentInstruction: String {
        self == .equipmentAdjusted
            ? L10n.text("This target was adjusted to fit the available equipment.")
            : L10n.text("To keep progressing, add external load or switch to a harder variation.")
    }

    /// What the reason asks for today, with the numbers of the target.
    func instruction(_ context: ReasonContext) -> String {
        switch self {
        case .noHistory, .lighterStartForProfile, .repeatBaseline, .repeatWithoutEffort, .repeatWithoutComparableSets,
             .repeatAfterHighEffort, .repeatWithoutUsableEstimate,
             .holdLoadAfterHighEffort, .repeatBeforeLoadJump, .repeatBeforeLargeRepRangeJump,
             .reducedAfterHighEffort, .holdAssistance:
            return baselineInstruction(context)
        case .topOfRangeReached, .addRepsBeforeLoad, .belowRangeTwice, .allRepsCompleted, .repeatAfterMiss,
             .resetAfterMisses, .resetAfterHighEffortOrMisses, .nextRepBlock, .loadFromEstimatedOneRepMax:
            return progressionInstruction(context)
        case .equipmentAdjusted, .noLoadIncrementAvailable, .rotationEffortCap, .lightEffortCap, .strengthMaintenance,
             .plannedWeek, .returnSession, .deloadWeek:
            return adjustedInstruction(context)
        }
    }

    private func baselineInstruction(_ context: ReasonContext) -> String {
        let format = context.format
        switch self {
        case .noHistory:
            return L10n.format(
                "First time: choose a weight for {1} reps that leaves about {2} more in reserve ({3}).",
                context.reps, format.number(max(0, 10 - context.rpe)),
                context.effortScale.text(rpe: context.rpe, format: format)
            )
        case .lighterStartForProfile:
            return context.isAssisted
                ? L10n.text("Start with more help to work in this exercise's suggested rep range.")
                : L10n.text("Start with a lighter load to work in this exercise's suggested rep range.")
        case .holdAssistance:
            return L10n.text("Keep the same help today.")
        case .repeatBaseline:
            return L10n.text("Use your last session's working sets as today's starting point.")
        case .repeatWithoutUsableEstimate:
            return L10n.text("Keep the load. An estimate needs a loaded set of 12 reps or fewer.")
        case .repeatWithoutComparableSets:
            return L10n.text("Keep the load until you have comparable working sets at the same weight.")
        case .repeatWithoutEffort:
            return L10n.text("Repeat today's target and log how many reps you had left to guide the next session.")
        case .repeatAfterHighEffort, .holdLoadAfterHighEffort:
            return holdExplanation(for: context.exercise, target: context.target) ?? ""
        case .repeatBeforeLoadJump:
            return L10n.text(
                "Keep the last load. A smaller weight increment in exercise settings can help you progress."
            )
        case .repeatBeforeLargeRepRangeJump, .reducedAfterHighEffort:
            return holdExplanation(for: context.exercise, target: context.target) ?? ""
        default: preconditionFailure("Expected a baseline reason")
        }
    }

    private func progressionInstruction(_ context: ReasonContext) -> String {
        let format = context.format
        switch self {
        case let .topOfRangeReached(reps):
            return context.topOfRangeReached(reps)
        case .addRepsBeforeLoad:
            return context.addRepsBeforeLoad()
        case .belowRangeTwice:
            return context.belowRangeTwice()
        case .allRepsCompleted:
            return context.allRepsCompleted()
        case .repeatAfterMiss:
            return L10n.format(
                "Today: repeat {1} and try to complete every rep. Last time some were missing.", context.weight
            )
        case let .resetAfterMisses(misses):
            return context.reset(sessions: misses, highEffort: false)
        case let .resetAfterHighEffortOrMisses(sessions):
            return context.reset(sessions: sessions, highEffort: true)
        case let .nextRepBlock(reps):
            return L10n.format("Today is the {1}-rep block of your cycle.", reps)
        case let .loadFromEstimatedOneRepMax(estimate, percent):
            return L10n.format(
                "Today: {1}, which is {2} of your estimated max ({3}) for {4} reps at {5}.",
                context.weight, format.number(percent, maxFractionDigits: 0) + " %",
                format.weight((estimate * 10).rounded() / 10), context.reps,
                context.effortScale.text(rpe: context.rpe, format: format)
            )
        default: preconditionFailure("Expected a progression reason")
        }
    }

    private func adjustedInstruction(_ context: ReasonContext) -> String {
        let format = context.format
        switch self {
        case .equipmentAdjusted, .noLoadIncrementAvailable:
            return equipmentInstruction
        case let .lightEffortCap(maximumRPE):
            return L10n.format(
                "Light option: no load increase and {1} at most.",
                context.effortScale.text(rpe: maximumRPE, format: format)
            )
        case let .rotationEffortCap(maximumRPE):
            return L10n.format(
                "After your run: no load increase and {1} at most.",
                context.effortScale.text(rpe: maximumRPE, format: format)
            )
        case .strengthMaintenance:
            return L10n.text(
                "Your chosen maintenance dose caps working sets. Keep familiar loading; recovery limits still apply."
            )
        case let .plannedWeek(week, sets, offset):
            return context.plannedWeek(week: week, sets: sets, offset: offset)
        case let .returnSession(daysOff):
            return L10n.format(
                "{1} days since your last session. This workout aims for one more rep in reserve.", daysOff
            )
        case let .deloadWeek(sets, reduction, maximumRPE):
            return context.deloadWeek(sets: sets, reduction: reduction, maximumRPE: maximumRPE)
        default: preconditionFailure("Expected an adjustment reason")
        }
    }
}

extension ExerciseStatus {
    var text: String? {
        switch self {
        case .notEnoughData: nil
        case .progressing: L10n.text("Progressing")
        case .holding: L10n.text("Holding")
        case .stalled: L10n.text("Stalled")
        }
    }
}
