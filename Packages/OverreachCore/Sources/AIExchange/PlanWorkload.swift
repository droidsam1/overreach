import Analytics
import Domain
import Foundation

/// Estimates the prescribed workload before the plan is saved.
enum PlanWorkload {
    static let volumeEvidence = EvidenceReference(key: "volume-dose-response", level: .strong)
    static let deloadEvidence = EvidenceReference(key: "deload-design", level: .limited)
    static let timeEvidence = EvidenceReference(key: "plan-duration-estimate", level: .heuristic)

    struct Workload {
        var seconds = 0.0
        var direct: [MuscleGroup: Double] = [:]
        var missingExercises = 0
        var volume: [MuscleGroup: Double] = [:]
        var workingSets = 0.0
        var totalRPE = 0.0
    }

    static func warnings(
        for message: PlanMessage, planned: PlanImport, existing: [Routine], exercises: [Exercise],
        settings: [UUID: ProgressionSettings]
    ) -> [PlanWarning] {
        let catalog = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let routines = Dictionary(
            (existing + planned.routines.map(\.routine)).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest }
        )
        let effectiveSettings = settings.merging(planned.settings.map { ($0.exercise.id, $0.settings) }) { _, new in
            new
        }
        let proposals = zip(message.routines ?? [], planned.routines)
        let durationWarnings: [PlanWarning] = proposals.compactMap { proposal, change in
            guard let limit = proposal.maxDurationMinutes else { return nil }
            let session = workload(change.routine, catalog: catalog, settings: effectiveSettings)
            guard session.seconds > Double(limit) * 60 else { return nil }
            let minutes = Int(min((session.seconds / 60).rounded(.up), Double(Int32.max)))
            return .sessionDuration(routine: change.routine.name, minutes: minutes, limit: limit)
        }
        var blockWarnings: [PlanWarning] = []
        var previous: (weeklySets: Double, averageRPE: Double)?
        for (proposal, block) in zip(message.blocks ?? [], planned.blocks) {
            let routinesInOrder = block.routineIDs.compactMap { routines[$0] }
            var position = 0
            var weeklyLoads: [[Workload]] = []
            for week in 1...max(1, block.plannedWeeks ?? 1) {
                guard !routinesInOrder.isEmpty else { break }
                let rotation = routinesInOrder.map {
                    workload($0, catalog: catalog, settings: effectiveSettings,
                             adjustment: block.adjustment(week: week), blockFocus: block.focus)
                }
                let loads = (0..<block.plannedSessionsPerWeek).map { offset in
                    rotation[(position + offset) % rotation.count]
                }
                weeklyLoads.append(loads)
                position = (position + loads.count) % rotation.count
            }
            blockWarnings += volumeWarnings(block, weeks: weeklyLoads)
            let current = weeklyEffort(weeklyLoads)
            if proposal.isDeload == true, let previous, let current,
               current.weeklySets >= previous.weeklySets, current.averageRPE >= previous.averageRPE {
                blockWarnings.append(.unreducedDeload(block: block.name ?? block.focus.rawValue))
            }
            previous = current
        }
        return durationWarnings + blockWarnings
    }

    static func workload(
        _ routine: Routine, catalog: [UUID: Exercise], settings: [UUID: ProgressionSettings],
        adjustment: TrainingBlock.WeekAdjustment? = nil, blockFocus: TrainingFocus? = nil
    ) -> Workload {
        var result = Workload()
        var pairCounts: [UUID: Int] = [:]
        var serialTimes: [UUID: Double] = [:]
        let variant = AdaptedRoutineTargets.variant(in: adjustment, routineID: routine.id)
        for id in routine.exerciseIDs {
            let override = variant?.exercises.first { $0.exerciseID == id }
            if override?.omitted == true { continue }
            guard let exercise = catalog[id] else {
                result.missingExercises += 1
                continue
            }
            let stored = settings[id]
            let focus = stored?.focus ?? routine.focus ?? blockFocus
            let prescription = routine.prescriptionDetails(for: id)
            let scheme = ProgressionTargets.settings(
                for: exercise, stored: stored, focus: focus, prescription: prescription?.scheme
            ).scheme
            let rest = RestPrescription.resolve(
                focus: focus, profile: exercise.effectiveProgressionProfile, explicitRest: prescription?.restSeconds
            ).seconds
            if let hold = routine.hold(for: id) {
                let count = override?.workingSets ?? hold.sets
                result.seconds += SessionDurationEstimate.seconds(
                    setDurations: Array(repeating: Double(hold.seconds), count: max(0, count)), restSeconds: rest
                )
                continue
            }
            let target = ExerciseTarget(
                sets: Array(repeating: PlannedSet(weightKg: nil, reps: 1, targetRPE: scheme.targetRPE),
                            count: max(0, scheme.sets)),
                reasons: []
            )
            let adjusted = variant != nil ? AdaptedRoutineTargets.applied(override, to: target)
                : adjustment.map { PlanWeekAdjustment.applied($0, week: $0.week, to: target) } ?? target
            let sets = Double(adjusted.sets.count)
            let serial = SessionDurationEstimate.seconds(
                setDurations: Array(repeating: nil, count: adjusted.sets.count), restSeconds: rest,
                unilateral: exercise.effectiveProgressionProfile == .unilateral
            )
            result.seconds += serial
            pairCounts[id] = adjusted.sets.count
            serialTimes[id] = serial
            result.workingSets += sets
            result.totalRPE += adjusted.sets.reduce(0) { $0 + $1.targetRPE }
            guard let rpe = adjusted.sets.first?.targetRPE, rpe >= StrengthMetrics.minimumEffectiveSetRPE else {
                continue
            }
            for muscle in exercise.primaryMuscles {
                result.direct[muscle, default: 0] += sets
            }
            StrengthMetrics.addEffectiveSets(sets, for: exercise, to: &result.volume)
        }
        for pair in routine.pairs {
            guard let firstCount = pairCounts[pair.first], let secondCount = pairCounts[pair.second] else { continue }
            let paired = PairedSets.duration(
                pair, firstCount: firstCount, secondCount: secondCount, setSeconds: 30...30)
            result.seconds +=
                Double(paired.paired.upperBound)
                - (serialTimes[pair.first] ?? 0) - (serialTimes[pair.second] ?? 0)
        }
        return result
    }

    private static func weeklyEffort(_ weeks: [[Workload]]) -> (weeklySets: Double, averageRPE: Double)? {
        let sessions = weeks.flatMap { $0 }
        let sets = sessions.reduce(0) { $0 + $1.workingSets }
        guard sets > 0 else { return nil }
        return (sets / Double(weeks.count), sessions.reduce(0) { $0 + $1.totalRPE } / sets)
    }

    private static func volumeWarnings(_ block: TrainingBlock, weeks: [[Workload]]) -> [PlanWarning] {
        let guide = StallDetection.Thresholds().weeklySetRange.upperBound
        var peak: [MuscleGroup: Double] = [:]
        for week in weeks {
            var total: [MuscleGroup: Double] = [:]
            for load in week {
                for (muscle, sets) in load.volume {
                    total[muscle, default: 0] += sets
                }
            }
            for (muscle, sets) in total {
                peak[muscle] = max(peak[muscle, default: 0], sets)
            }
        }
        return MuscleGroup.allCases.compactMap { muscle in
            guard let sets = peak[muscle], sets > guide else { return nil }
            return .weeklyVolume(block: block.name ?? block.focus.rawValue, muscle: muscle, sets: sets, guide: guide)
        }
    }
}
