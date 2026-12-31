import Domain
import Foundation

/// Read-only, bounded weekly experiment. Thresholds are coaching heuristics.
public enum MuscleSetPreview {
    public enum Reason: Sendable { case prioritizedStall, ongoingProgress, repeatedPoorTolerance }
    public enum Choice: Int, Sendable {
        case decrease = -1, keep = 0, increase = 1
        public var reason: Reason {
            switch self {
            case .increase: .prioritizedStall
            case .keep: .ongoingProgress
            case .decrease: .repeatedPoorTolerance
            }
        }
        /// Evidence for the reason behind this choice.
        public var evidence: EvidenceReference {
            EvidenceReference(key: "muscle-set-preview", level: .heuristic)
        }
    }
    public enum Signal: Sendable { case progressing, stalled, poorTolerance }
    public struct Observation: Sendable {
        public let exerciseID: UUID
        public let date: CalendarDay
        public let signal: Signal
        public let comparable: Bool
        public init(exerciseID: UUID, date: CalendarDay, signal: Signal, comparable: Bool) {
            self.exerciseID = exerciseID
            self.date = date
            self.signal = signal
            self.comparable = comparable
        }
    }

    public struct Week: Sendable {
        public let number: Int
        public let before: MuscleBalance.SessionVolume
        public let after: MuscleBalance.SessionVolume
        /// Lower-body work in the rotation, including unchanged adjacent exercises.
        public let legSetsBefore: Double
        public let legSetsAfter: Double
    }

    public enum Result: Sendable {
        case preview(Choice, weeks: [Week])
        case unavailable
    }

    public struct Plan: Sendable {
        public let block: TrainingBlock
        public let routines: [Routine]
        public let exercises: [UUID: Exercise]
        public let settings: [UUID: ProgressionSettings]?
        public let maintenance: StrengthMaintenanceIntent?
        public init(block: TrainingBlock, routines: [Routine], exercises: [UUID: Exercise],
                    settings: [UUID: ProgressionSettings]?, maintenance: StrengthMaintenanceIntent? = nil) {
            self.block = block
            self.routines = routines
            self.exercises = exercises
            self.settings = settings
            self.maintenance = maintenance
        }
    }

    public struct Evidence: Sendable {
        public let observations: [Observation]
        public let prioritized: Bool
        public let ceilings: [MuscleGroup: Double]
        public let conflictingLegWork: Bool?
        public init(observations: [Observation], prioritized: Bool, ceilings: [MuscleGroup: Double],
                    conflictingLegWork: Bool?) {
            self.observations = observations
            self.prioritized = prioritized
            self.ceilings = ceilings
            self.conflictingLegWork = conflictingLegWork
        }
    }

    /// The caller supplies matched observations and an explicit fractional ceiling for each affected muscle.
    public static func evaluate(
        plan: Plan, weeks: ClosedRange<Int>, nomination: (routine: UUID, exercise: UUID),
        evidence: Evidence, calendar: Calendar = .current
    ) -> Result {
        let experiment = Experiment(plan: plan, nomination: nomination, evidence: evidence, calendar: calendar)
        guard weeks.lowerBound >= 1, weeks.upperBound <= 52, weeks.count <= 4,
              plan.block.plannedWeeks.map({ weeks.upperBound <= $0 }) == true,
              experiment.valid, experiment.permitsWindow(weeks), let choice = experiment.choice
        else { return .unavailable }
        var result: [Week] = []
        for number in weeks {
            guard let week = experiment.project(number, choice: choice) else { return .unavailable }
            result.append(week)
        }
        return .preview(choice, weeks: result)
    }

    /// Validate every required routine before projecting any weekly volume.
    public static func supportsRoutine(
        _ routine: Routine, exercises: [UUID: Exercise], settings: [UUID: ProgressionSettings]
    ) -> Bool {
        guard routine.effectiveKind == .strength, !routine.exerciseIDs.isEmpty, routine.holds.isEmpty
        else { return false }
        return routine.exerciseIDs.allSatisfy { id in
            guard let exercise = exercises[id], supports(exercise) else { return false }
            let config = ProgressionTargets.settings(
                for: exercise, stored: settings[id], focus: settings[id]?.focus ?? routine.focus,
                prescription: routine.prescription(for: id)
            )
            return (1...20).contains(config.scheme.sets)
        }
    }

static func supports(_ exercise: Exercise) -> Bool {
        guard let profile = exercise.effectiveProgressionProfile else { return false }
        switch profile {
        case .primary, .deadlift, .compound, .unilateral, .bodyweightStrength, .bodyweightAccessory,
             .assistedBodyweight, .isolation, .highRepAccessory, .dynamicCore: return true
        case .isometric, .power, .conditioning: return false
        }
    }

    private struct Experiment {
        let plan: Plan
        let nomination: (routine: UUID, exercise: UUID)
        let evidence: Evidence
        let calendar: Calendar

        var exercise: Exercise? { plan.exercises[nomination.exercise] }
        var routine: Routine? { plan.routines.first { $0.id == nomination.routine } }

        var valid: Bool {
            guard plan.settings != nil, plan.block.weekAdjustments.isEmpty,
                  let exercise, !exercise.needsMuscleMapping, !exercise.primaryMuscles.isEmpty,
                  MuscleSetPreview.supports(exercise),
                  exercise.primaryMuscles.union(exercise.secondaryMuscles).allSatisfy({ !$0.isLegacyAggregate }),
                  let routine, routine.holds.isEmpty,
                  routine.exerciseIDs.filter({ $0 == nomination.exercise }).count == 1,
                  plan.block.routineIDs.filter({ $0 == nomination.routine }).count == 1,
                  plan.block.routineIDs.allSatisfy(validRoutine),
                  evidence.observations.count >= 2,
                  evidence.observations.allSatisfy({ $0.exerciseID == nomination.exercise && $0.comparable }),
                  zip(evidence.observations, evidence.observations.dropFirst()).allSatisfy({ $0.date < $1.date })
            else { return false }
            let affected = exercise.primaryMuscles.union(exercise.secondaryMuscles)
            return !affected.contains(where: { $0.region == .lower }) || evidence.conflictingLegWork == false
        }

        func validRoutine(_ id: UUID) -> Bool {
            guard let routine = plan.routines.first(where: { $0.id == id }), let settings = plan.settings else {
                return false
            }
            return MuscleSetPreview.supportsRoutine(routine, exercises: plan.exercises, settings: settings)
        }

        func permitsWindow(_ weeks: ClosedRange<Int>) -> Bool {
            let start = plan.block.start.adding(days: (weeks.lowerBound - 1) * 7, calendar: calendar)
            let end = plan.block.start.adding(days: (weeks.upperBound - 1) * 7 + 6, calendar: calendar)
            guard let latest = evidence.observations.last, latest.date < start else { return false }
            if let maintenance = plan.maintenance {
                guard maintenance.isValid, maintenance.end < start || maintenance.start > end else { return false }
            }
            return true
        }

        var choice: Choice? {
            guard let latest = evidence.observations.last else { return nil }
            if evidence.observations.suffix(2).allSatisfy({ $0.signal == .poorTolerance }) { return .decrease }
            if latest.signal == .progressing { return .keep }
            if latest.signal == .stalled && evidence.prioritized { return .increase }
            return nil
        }

        func occursOnce(in week: Int) -> Bool {
            let rotation = plan.block.routineIDs
            guard !rotation.isEmpty else { return false }
            let count = plan.block.plannedSessionsPerWeek
            let offset = ((week - 1) % rotation.count) * (count % rotation.count) % rotation.count
            let ordered = Array(rotation[offset...]) + Array(rotation[..<offset])
            let extra = ordered.firstIndex(of: nomination.routine).map { $0 < count % rotation.count ? 1 : 0 } ?? 0
            return count / rotation.count + extra == 1
        }

        func project(_ number: Int, choice: Choice) -> Week? {
            guard let exercise, let routine, let settings = plan.settings, occursOnce(in: number) else { return nil }
            let config = ProgressionTargets.settings(
                for: exercise, stored: settings[exercise.id], focus: settings[exercise.id]?.focus ?? routine.focus,
                prescription: routine.prescription(for: exercise.id)
            )
            guard (1...20).contains(config.scheme.sets),
                  (1...20).contains(config.scheme.sets + choice.rawValue) else { return nil }
            let day = plan.block.start.adding(days: (number - 1) * 7, calendar: calendar)
            guard let projection = MuscleBalance.weekProjection(
                block: plan.block, context: .init(week: number, day: day), routines: plan.routines,
                exercises: plan.exercises, exerciseSettings: settings
            ) else { return nil }
            let affected = exercise.primaryMuscles.union(exercise.secondaryMuscles)
            let before = projection.weekly
            guard !before.hasUnmappedSets, before.ambiguousMuscles.isDisjoint(with: affected) else { return nil }
            let after = adjusted(before, exercise: exercise, choice: choice)
            if affected.contains(where: {
                guard let cap = evidence.ceilings[$0], cap.isFinite else { return true }
                return (after.fractionalSets[$0] ?? 0) > cap
            }) { return nil }
            return Week(number: number, before: before, after: after,
                        legSetsBefore: legs(before), legSetsAfter: legs(after))
        }

        func adjusted(
            _ before: MuscleBalance.SessionVolume, exercise: Exercise, choice: Choice
        ) -> MuscleBalance.SessionVolume {
            guard choice != .keep else { return before }
            var unit = MuscleBalance.SessionVolume()
            unit.record(1, of: exercise)
            let delta = Double(choice.rawValue)
            var after = before
            after.workingSets += delta
            for (muscle, sets) in unit.directSets { after.directSets[muscle, default: 0] += sets * delta }
            for (muscle, sets) in unit.fractionalSets { after.fractionalSets[muscle, default: 0] += sets * delta }
            for (pattern, sets) in unit.patternSets { after.patternSets[pattern, default: 0] += sets * delta }
            after.pushSets += unit.pushSets * delta
            return after
        }

        func legs(_ volume: MuscleBalance.SessionVolume) -> Double {
            volume.fractionalSets.filter { $0.key.region == .lower }.values.reduce(0, +)
        }
    }
}
