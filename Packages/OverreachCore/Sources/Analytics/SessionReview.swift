import Domain
import Foundation

/// How an exercise went against the target it had when the session started.
public enum TargetOutcome: Hashable, Sendable {
    /// Every planned set done, with more reps, more load or more sets somewhere.
    case exceeded
    case met
    /// Some planned reps or sets were missing.
    case below(repsShort: Int)
    /// Left unfinished and kept out of progression.
    case unfinished
    /// No target to compare with (first time, or no load).
    case noTarget
}

/// A personal best of one lift in this session. Only strictly better than every earlier session counts: equal is not
/// a record, and the first session of a lift has nothing to beat.
public enum SessionRecord: Hashable, Sendable {
    case estimatedOneRepMax(kg: Double, previousKg: Double)
    case repsAtWeight(weightKg: Double, reps: Int, previousReps: Int)
    /// Most load × reps of working sets for this lift in one session.
    case volume(kg: Double, previousKg: Double)
}

/// One exercise of a finished session, compared with its target and its history.
public struct ExerciseReview: Hashable, Sendable {
    public let exercise: Exercise
    public let outcome: TargetOutcome
    public enum ProgressionExclusion: Hashable, Sendable {
        case reducedDay, effortCap, differentExecutionStandard, volumeTrial
    }
    /// Planned lighter work can meet its session target without advancing regular progression.
    public let progressionExclusion: ProgressionExclusion?
    /// Working sets done, and the target the session started with.
    public let done: ExerciseExposure
    public let target: ExerciseTarget?
    /// Mean RPE of the working sets that have one.
    public let averageRPE: Double?
    /// A best set (estimated 1RM, or else reps at a load) first, then a volume record; empty without one.
    public let records: [SessionRecord]
    /// Target for the next session, now that this one counts.
    public let nextTarget: ExerciseTarget
    public let statusBefore: ExerciseStatus
    public let statusAfter: ExerciseStatus
}

/// A finished session in numbers: totals, plan adherence, records, what comes next.
public struct SessionReview: Hashable, Sendable {
    public let session: StrengthSession
    public let workingSets: Int
    public let tonnageKg: Double
    public let effectiveSets: [MuscleGroup: Double]
    public let exercises: [ExerciseReview]
    public let effortAlignment: [EffortAlignment.Finding]
    public let routineEffort: [RoutineEffortReview]

    public struct RoutineEffortReview: Hashable, Sendable {
        public let pattern: EffortAlignment.RoutinePattern
        public let effectiveSets: [MuscleGroup: Double]
        public let protectedExerciseIDs: [UUID]
        public let volumePreview: VolumePreview?
    }

    public struct VolumePreview: Hashable, Sendable {
        public let exerciseID: UUID
        public let exerciseSets: Int
        public let combinedSets: Int
    }
    /// The last earlier session with the same name, to compare volume.
    public let previous: StrengthSession?
    public let previousTonnageKg: Double?

    /// Exercises that had a target.
    public var exercisesWithTarget: Int {
        exercises.filter { ![.noTarget, .unfinished].contains($0.outcome) }.count
    }

    /// Exercises that met or beat their target.
    public var exercisesOnTarget: Int {
        exercises.filter { $0.outcome == .met || $0.outcome == .exceeded }.count
    }
}

/// Reviews a finished session. Pure: everything comes from the session, its targets and the earlier history.
public enum SessionReviewer {
    /// - Parameters:
    ///   - targets: the target each exercise had when the session started, by exercise id.
    ///   - history: sessions before this one.
    public static func review(
        _ session: StrengthSession,
        targets: [UUID: ExerciseTarget],
        history: [StrengthSession],
        exercises: [Exercise],
        settings: [UUID: ProgressionSettings],
        routine: Routine? = nil, weightUnit: WeightUnit = .kilograms, goal: TrainingGoal? = nil,
        symptomDays: Set<CalendarDay> = []
    ) -> SessionReview {
        let byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let earlier = history.filter { $0.id != session.id && $0.startedAt < session.startedAt }
        let previous = earlier
            .filter { $0.name.localizedCaseInsensitiveCompare(session.name) == .orderedSame }
            .max { $0.startedAt < $1.startedAt }
        let allSets = session.entries.flatMap(\.sets)
        let effort = EffortAlignment.findings(for: session, history: earlier)
        let priority = Set(goal?.priorityLifts ?? []).union(settings.keys.filter { settings[$0]?.isMainLift == true })
        return SessionReview(
            session: session,
            workingSets: allSets.filter(\.isWorking).count,
            tonnageKg: StrengthMetrics.tonnage(of: allSets),
            effectiveSets: StrengthMetrics.effectiveSets(in: session, exercises: byID),
            exercises: session.entries.compactMap { entry in
                byID[entry.exerciseID].map { exercise in
                    let config = configuration(
                        for: exercise, in: session, stored: settings[exercise.id], routine: routine,
                        weightUnit: weightUnit
                    )
                    return review(
                        entry, of: exercise, in: session, target: targets[exercise.id],
                        context: ReviewContext(
                            earlier: earlier, settings: config.settings, startFromBaseline: config.startFromBaseline,
                            weightUnit: weightUnit, catalog: byID, symptomDays: symptomDays
                        )
                    )
                }
            },
            effortAlignment: effort,
            routineEffort: routineEffort(
                effort, session: session, exercises: byID, routine: routine, priority: priority
            ),
            previous: previous,
            previousTonnageKg: previous.map { StrengthMetrics.tonnage(of: $0.entries.flatMap(\.sets)) }
        )
    }

    /// Reviews a past session against the targets the engine gave it from the history before it (e.g. from
    /// History). Settings are today's: a scheme changed since then is not reflected.
    public static func review(
        _ session: StrengthSession, history: [StrengthSession], exercises: [Exercise],
        settings: [UUID: ProgressionSettings], routine: Routine? = nil, weightUnit: WeightUnit = .kilograms,
        goal: TrainingGoal? = nil, symptomDays: Set<CalendarDay> = []
    ) -> SessionReview {
        let earlier = history.filter { $0.id != session.id && $0.startedAt < session.startedAt }
        var targets: [UUID: ExerciseTarget] = [:]
        for exercise in exercises where session.entries.contains(where: { $0.exerciseID == exercise.id }) {
            let before = ExerciseExposure.history(of: exercise.id, in: earlier)
            guard !before.isEmpty else { continue }
            let config = configuration(
                for: exercise, in: session, stored: settings[exercise.id], routine: routine, weightUnit: weightUnit
            )
            targets[exercise.id] = ProgressionTargets.next(
                history: before, settings: config.settings, startFromBaseline: config.startFromBaseline,
                weightUnit: weightUnit
            )
        }
        return review(
            session, targets: targets, history: history, exercises: exercises, settings: settings, routine: routine,
            weightUnit: weightUnit, goal: goal, symptomDays: symptomDays
        )
    }

    private static func routineEffort(
        _ findings: [EffortAlignment.Finding], session: StrengthSession, exercises: [UUID: Exercise],
        routine: Routine?, priority: Set<UUID>
    ) -> [SessionReview.RoutineEffortReview] {
        let matchingRoutine = routine?.id == session.routineID ? routine : nil
        let first = session.entries.first?.exerciseID
        let protected = session.entries.map(\.exerciseID).filter {
            $0 == first || $0 == matchingRoutine?.exerciseIDs.first || priority.contains($0)
        }
        return EffortAlignment.routinePatterns(in: findings).map { pattern in
            let exerciseIDs = Set(pattern.findings.map(\.exerciseID))
            var affected = session
            affected.entries = session.entries.filter { exerciseIDs.contains($0.exerciseID) }
            return SessionReview.RoutineEffortReview(
                pattern: pattern, effectiveSets: StrengthMetrics.effectiveSets(in: affected, exercises: exercises),
                protectedExerciseIDs: protected,
                volumePreview: volumePreview(pattern, routine: matchingRoutine, protected: Set(protected))
            )
        }
    }

    private static func volumePreview(
        _ pattern: EffortAlignment.RoutinePattern, routine: Routine?, protected: Set<UUID>
    ) -> SessionReview.VolumePreview? {
        guard pattern.direction == .harder, let routine, routine.effectiveKind == .strength,
              pattern.findings.allSatisfy({
                  $0.currentSets.planned == $0.currentSets.comparable
                      && $0.currentSets.planned == $0.currentSets.completed
                      && $0.previousSets.planned == $0.previousSets.comparable
                      && $0.previousSets.planned == $0.previousSets.completed
              }),
              let candidate = pattern.findings.last(where: {
                  !protected.contains($0.exerciseID) && routine.exerciseIDs.contains($0.exerciseID)
                      && $0.currentSets.planned >= 2
              }) else { return nil }
        return SessionReview.VolumePreview(
            exerciseID: candidate.exerciseID, exerciseSets: candidate.currentSets.planned,
            combinedSets: pattern.findings.reduce(0) { $0 + $1.currentSets.planned }
        )
    }

    private static func configuration(
        for exercise: Exercise, in session: StrengthSession, stored: ProgressionSettings?, routine: Routine?,
        weightUnit: WeightUnit
    ) -> (settings: ProgressionSettings, startFromBaseline: Bool) {
        let prescribed = routine?.prescription(for: exercise.id)
        let settings = ProgressionTargets.settings(
            for: exercise, stored: stored, focus: session.focus, prescription: prescribed, weightUnit: weightUnit
        )
        return (settings, stored == nil && prescribed == nil)
    }

    private struct ReviewContext {
        let earlier: [StrengthSession]
        let settings: ProgressionSettings
        let startFromBaseline: Bool
        let weightUnit: WeightUnit
        let catalog: [UUID: Exercise]
        let symptomDays: Set<CalendarDay>
    }

    private static func review(
        _ entry: ExerciseEntry, of exercise: Exercise, in session: StrengthSession, target: ExerciseTarget?,
        context: ReviewContext
    ) -> ExerciseReview {
        let earlier = context.earlier
        let settings = context.settings
        let startFromBaseline = context.startFromBaseline
        let weightUnit = context.weightUnit
        let catalog = context.catalog
        let exclusion: ExerciseReview.ProgressionExclusion?
        if entry.countsForProgression && entry.sets.contains(where: {
            !$0.hasComparableExecution && ($0.kind == .working || $0.kind == .failure) && ($0.reps ?? 0) > 0
        }) {
            exclusion = .differentExecutionStandard
        } else if entry.countsForProgression {
            exclusion = nil
        } else if entry.recordedStrengthTarget?.isReducedDay == true {
            exclusion = .reducedDay
        } else if entry.recordedStrengthTarget?.isVolumeTrialIncrease == true {
            exclusion = .volumeTrial
        } else if session.rotationCap?.action == .capped {
            exclusion = .effortCap
        } else {
            exclusion = nil
        }
        // Never reconstruct a lighter session's target from the regular progression prescription.
        let recorded = entry.targetForReview.map(ExerciseTarget.init(recorded:))
        let target = exclusion == nil || exclusion == .differentExecutionStandard ? recorded ?? target : recorded
        let working = entry.sets.filter(\.isWorking)
        let done = ExerciseExposure(date: session.startedAt, sets: working, comparableOnly: false)
        let comparableDone = ExerciseExposure(date: session.startedAt, sets: working)
        let before = ExerciseExposure.history(of: exercise.id, in: earlier)
        let comparable = before.filter { !$0.usesDifferentEquipment }
        let after = ExerciseExposure.history(of: exercise.id, in: earlier + [session])
        let rpes = working.compactMap(\.rpe)
        let volume = MuscleBalance.WeeklyMuscleVolume.forLift(
            exercise.id, sessions: earlier, exercises: catalog, now: session.startedAt
        )?.sets
        return ExerciseReview(
            exercise: exercise,
            outcome: exclusion == .differentExecutionStandard
                ? changedExecutionOutcome(entry: entry, done: comparableDone, target: target)
                : outcome(of: entry, done: done, target: target, plannedExclusion: exclusion != nil),
            progressionExclusion: exclusion,
            done: done,
            target: target,
            averageRPE: rpes.isEmpty ? nil : rpes.reduce(0, +) / Double(rpes.count),
            records: entry.targetForReview?.differentEquipment == true
                ? [] : records(in: comparableDone, before: comparable),
            nextTarget: ProgressionTargets.next(
                history: after, settings: settings, startFromBaseline: startFromBaseline, weightUnit: weightUnit
            ),
            statusBefore: StallDetection.status(
                history: before, settings: settings, weeklyFractionalSets: volume, symptomDays: context.symptomDays
            ),
            statusAfter: StallDetection.status(
                history: after, settings: settings, weeklyFractionalSets: volume, symptomDays: context.symptomDays
            )
        )
    }

    /// Compare only prescribed sets whose execution remained standard. Keep the original sets in the report.
    private static func changedExecutionOutcome(
        entry: ExerciseEntry, done: ExerciseExposure, target: ExerciseTarget?
    ) -> TargetOutcome {
        guard !done.sets.isEmpty, let target else { return .noTarget }
        let performed = entry.sets.filter { $0.kind == .working || $0.kind == .failure }
        let links = entry.recordedStrengthTarget?.performedSetIDs
        let unavailable = Set(entry.targetForReview?.unavailableSetIndices ?? [])
        let available = target.sets.indices.filter { !unavailable.contains($0) }
        let matches = available.compactMap { index -> (PlannedSet, WorkoutSet?)? in
            let actual: WorkoutSet?
            if let links {
                actual = performed.first { $0.id == links[index] }
            } else if performed.count >= target.sets.count, performed.indices.contains(index) {
                actual = performed[index]
            } else if let position = available.firstIndex(of: index), performed.indices.contains(position) {
                actual = performed[position]
            } else {
                actual = nil
            }
            return actual?.hasComparableExecution == false ? nil : (target.sets[index], actual)
        }
        guard !matches.isEmpty, matches.allSatisfy({ $0.0.weightKg != nil }) else { return .noTarget }
        let shortfall = matches.map { max(0, $0.0.reps - ($0.1?.reps ?? 0)) }.max() ?? 0
        if shortfall > 0 || matches.contains(where: { planned, actual in
            (actual?.weightKg ?? 0) < (planned.weightKg ?? 0) - 0.001
        }) {
            return .below(repsShort: shortfall)
        }
        return matches.contains { planned, actual in
            (actual?.reps ?? 0) > planned.reps || (actual?.weightKg ?? 0) > (planned.weightKg ?? 0) + 0.001
        } ? .exceeded : .met
    }
    static func outcome(
        of entry: ExerciseEntry, done: ExerciseExposure, target: ExerciseTarget?, plannedExclusion: Bool
    ) -> TargetOutcome {
        if !entry.countsForProgression {
            guard plannedExclusion else { return .unfinished }
            guard let target else { return .noTarget }
            if let performedIDs = entry.recordedStrengthTarget?.performedSetIDs {
                let completed = Set(done.sets.map(\.id))
                guard target.sets.indices.allSatisfy({ index in
                    performedIDs[index].map { completed.contains($0) } == true
                }) else { return .unfinished }
            } else if done.sets.count < target.sets.count {
                return .unfinished
            }
        }
        if let target, let performedIDs = entry.recordedStrengthTarget?.performedSetIDs {
            return outcome(target: target, performedIDs: performedIDs, sets: done.sets)
        }
        guard let target, let met = ProgressionTargets.didMeet(target, in: done) else { return .noTarget }
        guard met else { return .below(repsShort: StallDetection.shortfall(of: target, in: done)) }
        let beat = done.sets.count > target.sets.count || zip(target.sets, done.sets).contains { planned, set in
            (set.reps ?? 0) > planned.reps || (set.weightKg ?? 0) > (planned.weightKg ?? 0) + 0.001
        }
        return beat ? .exceeded : .met
    }

    private static func outcome(
        target: ExerciseTarget, performedIDs: [Int: UUID], sets: [WorkoutSet]
    ) -> TargetOutcome {
        guard target.sets.allSatisfy({ $0.weightKg != nil }) else { return .noTarget }
        let matches = target.sets.enumerated().map { index, target in
            (target, sets.first { $0.id == performedIDs[index] })
        }
        let shortfall = matches.map { max(0, $0.0.reps - ($0.1?.reps ?? 0)) }.max() ?? 0
        if shortfall > 0 || matches.contains(where: { planned, done in
            (done?.weightKg ?? 0) < (planned.weightKg ?? 0) - 0.001
        }) {
            return .below(repsShort: shortfall)
        }
        return sets.count > target.sets.count || matches.contains { planned, done in
            (done?.reps ?? 0) > planned.reps || (done?.weightKg ?? 0) > (planned.weightKg ?? 0) + 0.001
        } ? .exceeded : .met
    }

    /// A best set, then a volume record, when this session beats every earlier one.
    static func records(in done: ExerciseExposure, before: [ExerciseExposure]) -> [SessionRecord] {
        [bestSet(in: done, before: before), volume(in: done, before: before)].compactMap { $0 }
    }

    /// More working load × reps than any earlier session of the lift. Lifts without load have no volume record.
    static func volume(in done: ExerciseExposure, before: [ExerciseExposure]) -> SessionRecord? {
        let today = StrengthMetrics.tonnage(of: done.sets)
        guard today > 0, let previous = before.map({ StrengthMetrics.tonnage(of: $0.sets) }).max(), previous > 0,
              today > previous + 0.001 else { return nil }
        return .volume(kg: today, previousKg: previous)
    }

    /// A new best estimated 1RM, or else more reps than ever at one of today's loads.
    static func bestSet(in done: ExerciseExposure, before: [ExerciseExposure]) -> SessionRecord? {
        guard !before.isEmpty else { return nil }
        if let best = done.bestEstimatedOneRepMax,
           let previous = before.compactMap(\.bestEstimatedOneRepMax).max(), best > previous + 0.05 {
            return .estimatedOneRepMax(kg: best, previousKg: previous)
        }
        let earlierSets = before.flatMap(\.sets)
        var found: SessionRecord?
        for set in done.sets {
            guard let weight = set.weightKg, weight > 0, let reps = set.reps else { continue }
            let atWeight = earlierSets.filter { StrengthPerformance.sameLoad($0.weightKg ?? 0, weight) }
                .compactMap(\.reps)
            guard let previous = atWeight.max(), reps > previous else { continue }
            if case let .repsAtWeight(bestWeight, _, _) = found, bestWeight >= weight { continue }
            found = .repsAtWeight(weightKg: weight, reps: reps, previousReps: previous)
        }
        return found
    }
}
