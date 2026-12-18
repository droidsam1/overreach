import Domain
import Foundation

/// A plan view reconstructed from shared fields. Exercise identifiers are local to the context adapter.
public enum ContextPlanSnapshot {
    public enum Failure: Error {
        case missingCatalog
        case incompletePlan
    }

    public static func make(
        _ pack: ContextPack, today: CalendarDay, calendar: Calendar,
        availability: [CalendarDay: PlanEvaluationSnapshot.Availability] = [:]
    ) throws -> PlanEvaluationSnapshot {
        guard !pack.catalog.isEmpty else { throw Failure.missingCatalog }
        let records = AthleteAnalysisRecords(pack, calendar: calendar)
        let exercises = Array(Set(pack.catalog)).sorted().map { name in
            let id = AthleteAnalysisRecords.exerciseID(name)
            return records.exercises[id] ?? Exercise(id: id, name: name, primaryMuscles: [])
        }
        let routines = try pack.routines.map(routine)
        let settings = try pack.exercises.compactMap { info -> (UUID, ProgressionSettings)? in
            guard let setting = info.progression else { return nil }
            return (
                AthleteAnalysisRecords.exerciseID(info.name),
                ProgressionSettings(scheme: try scheme(setting.scheme), incrementKg: setting.incrementKg,
                                    isMainLift: setting.isMainLift,
                                    focus: setting.focus.flatMap(TrainingFocus.init(rawValue:)))
            )
        }
        var profile = AthleteProfile()
        profile.goal = try pack.athlete.goal.map { try goal($0, calendar: calendar) }
        profile.declaredBlocks = try pack.athlete.declaredBlocks.map {
            try block($0, routines: routines, exercises: ExerciseLookup(exercises))
        }
        let coversPreviousWeek = PlanImporter.day(pack.period.from).map {
            $0 <= today.adding(days: -7, calendar: calendar)
        } == true && PlanImporter.day(pack.period.to).map {
            $0 >= today.adding(days: -1, calendar: calendar)
        } == true
        return PlanEvaluationSnapshot(
            today: today, calendar: calendar, exercises: exercises, routines: routines,
            settings: Dictionary(settings, uniquingKeysWith: { first, _ in first }), profile: profile,
            runs: records.runs.isEmpty ? nil : records.runs.map(\.value),
            availability: availability, strengthSessions: records.sessions.map(\.value),
            coversPreviousRunningWeek: coversPreviousWeek
        )
    }

    private static func scheme(_ input: ContextPack.Scheme) throws -> ProgressionScheme {
        let sets = input.sets
        let rpe = input.targetRPE
        switch (input.type, input.minReps, input.maxReps, input.reps, input.repBlocks) {
        case let ("doubleProgression", minimum?, maximum?, _, _):
            return .doubleProgression(sets: sets, minReps: minimum, maxReps: maximum, targetRPE: rpe)
        case let ("linearLoad", _, _, reps?, _):
            return .linearLoad(sets: sets, reps: reps, targetRPE: rpe)
        case let ("repCycle", _, _, _, blocks?):
            return .repCycle(sets: sets, repBlocks: blocks, targetRPE: rpe)
        case let ("rpeBased", _, _, reps?, _):
            return .rpeBased(sets: sets, reps: reps, targetRPE: rpe)
        default:
            throw Failure.incompletePlan
        }
    }

    private static func routine(_ input: ContextPack.RoutineInfo) throws -> Routine {
        guard let id = UUID(uuidString: input.id) else { throw Failure.incompletePlan }
        let exerciseID = AthleteAnalysisRecords.exerciseID
        let skillGoal = try self.skillGoal(input.skillGoal, exerciseID: exerciseID)
        let routine = try Routine(
            id: id, name: input.name, focus: input.focus.flatMap(TrainingFocus.init(rawValue:)),
            exerciseIDs: input.exercises.map(exerciseID), prescriptions: (input.prescriptions ?? []).map {
                try RoutinePrescription(exerciseID: exerciseID($0.exercise), scheme: scheme($0.scheme),
                                        restSeconds: $0.restSeconds)
            }, kind: input.kind.flatMap(Routine.Kind.init(rawValue:)), holds: (input.holds ?? []).map {
                RoutineHold(exerciseID: exerciseID($0.exercise), sets: $0.sets, seconds: $0.seconds)
            }, skillGoal: skillGoal
        )
        guard skillGoal == nil || routine.skillGoal == skillGoal else { throw Failure.incompletePlan }
        return routine
    }

    private static func skillGoal(
        _ input: ContextPack.SkillGoalInfo?, exerciseID: (String) -> UUID
    ) throws -> SkillGoal? {
        guard let input else { return nil }
        guard let measure = SkillGoal.Measure(rawValue: input.measure), input.target > 0 else {
            throw Failure.incompletePlan
        }
        switch measure {
        case .holdSeconds, .reps:
            guard let name = input.exercise, input.levels == nil else { throw Failure.incompletePlan }
            return SkillGoal(measure: measure, exerciseID: exerciseID(name), target: input.target)
        case .level:
            guard let levels = input.levels, input.exercise == nil else { throw Failure.incompletePlan }
            return SkillGoal(measure: measure, levels: levels.map(exerciseID), target: input.target)
        }
    }

    private static func block(
        _ input: ContextPack.Block, routines: [Routine], exercises: ExerciseLookup
    ) throws -> TrainingBlock {
        let byName = Dictionary(grouping: routines, by: \.name)
        func resolve(_ names: [String]?) throws -> [UUID] {
            try (names ?? []).map { name in
                guard let matches = byName[name], matches.count == 1, let id = matches.first?.id else {
                    throw Failure.incompletePlan
                }
                return id
            }
        }
        guard let start = PlanImporter.day(input.start), let focus = TrainingFocus(rawValue: input.focus) else {
            throw Failure.incompletePlan
        }
        let routineIndex = RoutineIndex(existing: routines)
        var block = try TrainingBlock(
            focus: focus, start: start, plannedWeeks: input.plannedWeeks, isDeclared: true, name: input.name,
            routineIDs: resolve(input.routines), sessionsPerWeek: input.sessionsPerWeek, planKey: input.id,
            minSessionsPerWeek: input.minSessionsPerWeek, maxSessionsPerWeek: input.maxSessionsPerWeek,
            optionalRoutineIDs: resolve(input.optionalRoutines),
            runSessions: (input.runSessions ?? []).map(runSession),
            strengthWindows: input.strengthWindows?.map { window in
                guard let id = routineIndex.id(for: window.routine) else {
                    throw Failure.incompletePlan
                }
                return .init(routineID: id, occurrence: window.occurrence, week: window.week,
                             startDay: window.startDay, endDay: window.endDay)
            }
        )
        var issues: [PlanIssue] = []
        block.weekAdjustments = try (input.weekAdjustments ?? []).map { adjustment in
            guard let week = adjustment.week else { throw Failure.incompletePlan }
            let variants = adjustment.routineVariants.map {
                PlanImporter.routineVariants(
                    $0, references: .init(allowed: Set(block.routineIDs + block.optionalRoutineIDs),
                                         routines: routineIndex, exercises: exercises),
                    field: "routineVariants", issues: &issues
                )
            }
            return .init(week: week, setsMultiplier: adjustment.setsMultiplier, rpeOffset: adjustment.rpeOffset,
                         runDoseMultiplier: adjustment.runDoseMultiplier, routineVariants: variants)
        }
        guard issues.isEmpty else { throw Failure.incompletePlan }
        return block
    }

    private static func runSession(_ input: ContextPack.RunSession) throws -> TrainingBlock.RunSession {
        guard let purpose = PlannedRun.Purpose(rawValue: input.purpose) else { throw Failure.incompletePlan }
        let weekdays = (input.preferredDays ?? []).compactMap { name in
            PlanImporter.weekdays.firstIndex(of: name).map { $0 + 1 }
        }
        return .init(key: input.id, purpose: purpose, durationMinutes: input.durationMinutes,
                     distanceMeters: input.distanceMeters, prescription: input.prescription,
                     isOptional: input.required == false, preferredWeekdays: weekdays,
                     avoidsDayAfterLowerBody: input.avoidDayAfterLowerBody == true)
    }

    private static func goal(_ input: ContextPack.Goal, calendar: Calendar) throws -> TrainingGoal {
        guard let kind = TrainingGoal.Kind(rawValue: input.kind) else { throw Failure.incompletePlan }
        var goal = TrainingGoal(
            kind: kind, targetDate: input.targetDate.flatMap(PlanImporter.day),
            priorityLifts: input.priorityLifts.map(AthleteAnalysisRecords.exerciseID),
            running: input.running.map {
                .init(distanceMeters: $0.distanceMeters, targetSeconds: $0.targetSeconds,
                      aimsForPainFree: $0.aimsForPainFree, requiresContinuousRunning: $0.continuous == true)
            }, priority: input.priority.flatMap(DisciplinePriority.init(rawValue:))
        )
        let schedule = input.runningSchedule ?? input.nextRun.map { [$0] } ?? []
        goal.setRunningSchedule(try schedule.map { entry in
            guard let day = PlanImporter.day(entry.day),
                  let purpose = PlannedRun.Purpose(rawValue: entry.purpose) else {
                throw Failure.incompletePlan
            }
            // Older packs did not include run IDs. Only explicit IDs in the source can address an app entry.
            let id = entry.id ?? UUID.stable("overreach.context.run:\(entry.day):\(entry.purpose)")
            // The context shares only the completion flag. The marker lets the importer protect the entry.
            let completion = entry.completed == true ? PlannedRunCompletion(
                RunActivity(id: id.uuidString, source: .app, startedAt: day.startDate(in: calendar),
                            durationSeconds: 0, distanceMeters: 0)
            ) : nil
            return PlannedRun(
                id: id, day: day, purpose: purpose, durationMinutes: entry.durationMinutes,
                distanceMeters: entry.distanceMeters, completion: completion, prescription: entry.prescription,
                racePriority: entry.racePriority.flatMap(PlannedRun.RacePriority.init(rawValue:)),
                originalDay: entry.originalDay.flatMap(PlanImporter.day), postponed: entry.postponed == true,
                isOptional: entry.optional == true
            )
        })
        return goal
    }
}
