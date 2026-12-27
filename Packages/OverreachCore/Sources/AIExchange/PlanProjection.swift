import Analytics
import Domain
import Foundation

extension PlanImporter {
    public static func currentPlan(snapshot: PlanEvaluationSnapshot) -> PlanEvaluation.Projection {
        PlanProjection(snapshot, history: PlanEvaluationHistory(snapshot)).value
    }

    /// Evaluate pasted text or file contents through the same reader and importer used by the app.
    public static func evaluate(_ candidate: String, snapshot: PlanEvaluationSnapshot) -> PlanEvaluation {
        let read = PlanMessageReader.read(candidate)
        let history = PlanEvaluationHistory(snapshot)
        let current = PlanProjection(snapshot, history: history)
        let proposal = try? read.get()
        let preview: PlanImport = switch read {
        case let .success(message):
            plan(message, exercises: snapshot.exercises, routines: snapshot.routines, settings: snapshot.settings,
                 profile: snapshot.profile, recentRuns: history.runs ?? [], today: snapshot.today,
                 calendar: snapshot.calendar)
        case let .failure(failure):
            failed(failure)
        }
        let proposed = preview.canImport ? PlanProjection(snapshot, history: history, preview: preview) : nil
        let version: Int? = switch read {
        case let .success(message): message.version
        case let .failure(.newerVersion(version)), let .failure(.unsupportedVersion(version)): version
        default: nil
        }
        return PlanEvaluation(
            asOf: snapshot.today, timeZone: snapshot.calendar.timeZone.identifier,
            candidateVersion: version, readable: proposal != nil, canImport: preview.canImport,
            mode: proposal.map { $0.isExtending ? "extend" : "replace" },
            errors: preview.issues.map(PlanEvaluation.Diagnostic.init),
            warnings: preview.warnings.map(PlanEvaluation.Diagnostic.init)
                + (proposed?.constraints ?? []) + (proposed?.runningReview ?? [])
                + (proposed?.continuousRunReview ?? []),
            current: current.value, proposed: proposed?.value, changes: proposed?.changes(preview),
            actualRunning: history.value,
            runningFitness: (proposed ?? current).runningAssessment?.estimate.map {
                .init(day: $0.day, source: String(describing: $0.source), distanceMeters: $0.distanceMeters,
                      seconds: $0.seconds, paceRangeSecondsPerKm: $0.trainingPaceRangeSecondsPerKm.map {
                          .init(fast: $0.lowerBound, slow: $0.upperBound)
                      })
            }
        )
    }
}

struct PlanProjection {
    let snapshot: PlanEvaluationSnapshot
    let history: PlanEvaluationHistory
    let blocks: [TrainingBlock]
    let goal: TrainingGoal?
    let routines: [UUID: Routine]
    let catalog: [UUID: Exercise]
    let settings: [UUID: ProgressionSettings]

    init(_ snapshot: PlanEvaluationSnapshot, history: PlanEvaluationHistory, preview: PlanImport? = nil) {
        self.snapshot = snapshot
        self.history = history
        let storedBlocks = snapshot.profile?.declaredBlocks ?? []
        blocks = preview?.applying(to: storedBlocks) ?? storedBlocks
        goal = preview?.applying(to: snapshot.profile?.goal) ?? snapshot.profile?.goal
        routines = Dictionary(
            (snapshot.routines + (preview?.routines.map(\.routine) ?? [])).map { ($0.id, $0) },
            uniquingKeysWith: { _, last in last }
        )
        catalog = Dictionary(snapshot.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        settings = snapshot.settings.merging(preview?.settings.map { ($0.exercise.id, $0.settings) } ?? []) { _, new in
            new
        }
    }

    var schedule: [PlannedRun] {
        (goal?.scheduledRuns ?? []).sorted { ($0.day, $0.id.uuidString) < ($1.day, $1.id.uuidString) }
    }

    var value: PlanEvaluation.Projection {
        .init(
            goalKind: goal?.kind, priority: goal?.priority, runningGoal: goal?.running,
            blocks: blocks.filter(\.isDeclared).sorted { $0.start < $1.start }.map(project),
            runs: schedule,
            routineEstimates: routines.values.sorted { $0.id.uuidString < $1.id.uuidString }.map {
                session($0, estimate($0, adjustment: nil, focus: nil))
            },
            runningWeeks: history.plannedWeeks(pendingRuns, snapshot: snapshot),
            datedStrength: (goal?.scheduledStrength ?? []).sorted {
                ($0.day, $0.id.uuidString) < ($1.day, $1.id.uuidString)
            }
        )
    }

    var pendingRuns: [PlannedRun] {
        schedule.filter { $0.day >= snapshot.today && $0.purpose != .rest && !$0.isPostponed && $0.completion == nil }
    }

    func changes(_ preview: PlanImport) -> PlanEvaluation.Changes {
        let outcome = preview.outcome(over: snapshot.profile, today: snapshot.today, calendar: snapshot.calendar)
        let stored = snapshot.profile?.goal?.scheduledRuns ?? []
        let preserved = stored.filter { $0.completion != nil && schedule.contains($0) }.count
        return .init(
            blocks: outcome.blocks.map { .init(id: $0.block.planKey, day: $0.block.start, action: $0.change) },
            runs: outcome.runs.map { .init(id: $0.run.id.uuidString, day: $0.run.day, action: $0.change) },
            routines: preview.routines.map { change in
                let before = snapshot.routines.first { $0.id == change.routine.id }
                let action: PlanOutcome.Change = before == change.routine ? .keep : (before == nil ? .add : .update)
                return .init(action: action, before: before, after: change.routine)
            },
            progression: preview.settings.map {
                .init(exerciseID: $0.exercise.id, before: snapshot.settings[$0.exercise.id], after: $0.settings)
            },
            completedRunsPreserved: preserved
        )
    }

    private func project(_ block: TrainingBlock) -> PlanEvaluation.Block {
        let target = block.plannedSessionsPerWeek
        let maximum = max(target, block.maxSessionsPerWeek ?? target)
        let minimum = block.requiredSessionsPerWeek
        let frequencies = Set([minimum, target, maximum, 2, 3].filter { (minimum...maximum).contains($0) }).sorted()
        let rotation = block.routineIDs.compactMap { routines[$0] }
        let first = firstWeek(of: block)
        let end = block.plannedWeeks ?? (first + 3)
        let initialPosition = nextPosition(block, rotation: rotation)
        var cursors = frequencies.map { _ in initialPosition }
        let weeks = (first..<max(first, end + 1)).map { index in
            week(block, index: index, rotation: rotation, frequencies: frequencies, cursors: &cursors)
        }
        return .init(id: block.planKey, name: block.name, start: block.start, focus: block.focus,
                     minimum: minimum, target: target, maximum: maximum, weeks: weeks)
    }

    private func nextPosition(_ block: TrainingBlock, rotation: [Routine]) -> Int {
        let start = snapshot.today.startDate(in: snapshot.calendar)
        let completed = snapshot.strengthSessions.filter { $0.isCompleted(through: start) && $0.startedAt < start }
        // Uncap this lookup so it can also seed a simulation when the current week's maximum has been met.
        var uncapped = block
        uncapped.maxSessionsPerWeek = nil
        let next = PlanSchedule.next(blocks: [uncapped], routines: rotation, sessions: completed,
                                     today: snapshot.today, calendar: snapshot.calendar)
        return rotation.firstIndex { $0.id == next?.routine.id } ?? 0
    }

    private func firstWeek(of block: TrainingBlock) -> Int {
        let calendar = snapshot.calendar
        let days = calendar.dateComponents(
            [.day], from: block.start.startDate(in: calendar), to: snapshot.today.startDate(in: calendar)
        ).day ?? 0
        return max(1, days / 7 + 1)
    }

    private func week(
        _ block: TrainingBlock, index: Int, rotation: [Routine], frequencies: [Int], cursors: inout [Int]
    ) -> PlanEvaluation.Week {
        let start = block.start.adding(days: 7 * (index - 1), calendar: snapshot.calendar)
        let adjustment = block.adjustment(week: index)
        let availability = snapshot.availability[start]
        let loads = rotation.map { estimate($0, adjustment: adjustment, focus: block.focus) }
        let scenarios = frequencies.enumerated().map { position, count in
            let slots = min(count, availability?.strengthSlots ?? count)
            let indices = rotation.isEmpty ? [] : (0..<slots).map { (cursors[position] + $0) % rotation.count }
            cursors[position] += indices.count
            return scenario(requested: count, routines: indices.map { rotation[$0] }, loads: indices.map { loads[$0] })
        }
        let optional = block.optionalRoutineIDs.compactMap { routines[$0] }.map {
            session($0, estimate($0, adjustment: adjustment, focus: block.focus))
        }
        let end = start.adding(days: 7, calendar: snapshot.calendar)
        let runs = pendingRuns.filter { $0.day >= start && $0.day < end }
        return .init(start: start, adjustment: adjustment, availability: availability, scenarios: scenarios,
                     optionalRoutines: optional, requiredRunning: history.planned(runs.filter { !$0.isOptional }),
                     optionalRunning: history.planned(runs.filter(\.isOptional)))
    }

    private func estimate(
        _ routine: Routine, adjustment: TrainingBlock.WeekAdjustment?, focus: TrainingFocus?
    ) -> PlanWorkload.Workload {
        PlanWorkload.workload(routine, catalog: catalog, settings: settings, adjustment: adjustment, blockFocus: focus)
    }

    private func session(_ routine: Routine, _ load: PlanWorkload.Workload) -> PlanEvaluation.Session {
        let rpe = load.workingSets > 0 ? load.totalRPE / load.workingSets : nil
        return .init(routineID: routine.id, name: routine.name, estimatedSeconds: load.seconds,
                     workingSets: load.workingSets, averageTargetRPE: rpe, missingExercises: load.missingExercises)
    }

    private func scenario(
        requested: Int, routines: [Routine], loads: [PlanWorkload.Workload]
    ) -> PlanEvaluation.Scenario {
        let muscles = MuscleGroup.allCases.compactMap { muscle -> PlanEvaluation.MuscleSets? in
            let fractional = loads.reduce(0) { $0 + ($1.volume[muscle] ?? 0) }
            guard fractional > 0 else { return nil }
            let direct = loads.reduce(0) { $0 + ($1.direct[muscle] ?? 0) }
            return .init(muscle: muscle, direct: direct, fractional: fractional)
        }
        let sessions = zip(routines, loads).map { session($0, $1) }
        return .init(requestedSessions: requested, sessions: sessions, setsByMuscle: muscles)
    }
}
