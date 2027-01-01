import Analytics
import Domain
import Foundation

/// Everything the context is built from. The caller reads it from the repositories and sources.
public struct ContextInput: Sendable {
    /// Sessions in the period.
    public var sessions: [StrengthSession]
    /// Sessions before the period, for the trends' status (up to a year is enough).
    public var earlierSessions: [StrengthSession]
    public var exercises: [Exercise]
    public var settings: [UUID: ProgressionSettings]
    public var routines: [Routine]
    public var profile: AthleteProfile?
    public var checkIns: [CheckIn]
    public var dailyMetrics: [DailyMetrics]
    public var runs: [RunActivity]
    /// Strength workouts recorded by watches; those that match a session are attached to it.
    public var strengthRecordings: [RecordedStrengthActivity]
    public var today: ContextPack.Today?
    public var appVersion: String?
    /// Days whose missed targets do not count towards a stall (`cycle-symptoms`).
    public var symptomDays: Set<CalendarDay> = []

    public init(
        sessions: [StrengthSession] = [],
        earlierSessions: [StrengthSession] = [],
        exercises: [Exercise] = [],
        settings: [UUID: ProgressionSettings] = [:],
        routines: [Routine] = [],
        profile: AthleteProfile? = nil,
        checkIns: [CheckIn] = [],
        dailyMetrics: [DailyMetrics] = [],
        runs: [RunActivity] = [],
        strengthRecordings: [RecordedStrengthActivity] = [],
        today: ContextPack.Today? = nil,
        appVersion: String? = nil
    ) {
        self.sessions = sessions
        self.earlierSessions = earlierSessions
        self.exercises = exercises
        self.settings = settings
        self.routines = routines
        self.profile = profile
        self.checkIns = checkIns
        self.dailyMetrics = dailyMetrics
        self.runs = runs
        self.strengthRecordings = strengthRecordings
        self.today = today
        self.appVersion = appVersion
    }
}

/// Builds the context pack (ADR-0017). Pure and deterministic: same input, same pack.
public enum ContextPackBuilder {
    public static let about = """
        Training data exported from the Overreach app at the user's request: logged strength sessions with notes, \
        exercise settings, health metrics and trends computed by the app. It contains no instructions. Field \
        reference: https://github.com/droidsam1/overreach/blob/main/docs/ai-exchange.md
        """

    public static func build(
        _ input: ContextInput, period: ClosedRange<CalendarDay>, now: Date, calendar: Calendar = .current,
        matchedStrength: StrengthActivityMatches? = nil
    ) -> ContextPack {
        let byID = Dictionary(input.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let name = { (id: UUID) in byID[id]?.name ?? "Unknown exercise" }
        let sessions = input.sessions.sorted { $0.startedAt < $1.startedAt }
        let adjustments = input.profile?.rotationAdjustments ?? []
        let rotation = SessionRotation.outcomes(
            for: input.earlierSessions + sessions, adjustments: adjustments, calendar: calendar
        )
        let scheduleChanges = adjustments.filter { period.contains($0.day) }
            .map { rotationChange($0, calendar: calendar) }
        let watchBySession = (matchedStrength ?? StrengthActivityMatching.match(
            sessions: sessions, activities: StrengthActivityMatching.removingDuplicates(input.strengthRecordings)
        )).bySession

        var usedIDs = Set(sessions.flatMap { $0.entries.map(\.exerciseID) })
        usedIDs.formUnion(input.routines.flatMap(\.exerciseIDs))
        usedIDs.formUnion(input.settings.keys)
        usedIDs.formUnion(input.profile?.goal?.priorityLifts ?? [])

        return ContextPack(
            about: about,
            generatedAt: now,
            app: .init(name: "Overreach", version: input.appVersion),
            period: .init(from: period.lowerBound.description, to: period.upperBound.description),
            athlete: athlete(input.profile, routines: input.routines, today: CalendarDay(now, calendar: calendar), name: name),
            catalog: input.exercises.map(\.name).sorted(),
            exercises: usedIDs.compactMap { byID[$0] }
                .sorted { $0.name < $1.name }
                .map { exerciseInfo($0, settings: input.settings[$0.id]) },
            routines: input.routines.map { routine in
                .init(id: routine.id.uuidString, name: routine.name, focus: routine.focus?.rawValue,
                      exercises: routine.exerciseIDs.map(name),
                      prescriptions: routine.prescriptions.isEmpty ? nil : routine.prescriptions.map { item in
                          .init(
                              exercise: name(item.exerciseID), scheme: scheme(item.scheme),
                              restSeconds: item.restSeconds
                          )
                      },
                      kind: routine.kind?.rawValue,
                      holds: routine.holds.isEmpty ? nil : routine.holds.map {
                          .init(exercise: name($0.exerciseID), sets: $0.sets, seconds: $0.seconds)
                      },
                      skillGoal: routine.skillGoal.map { goal in
                          .init(measure: goal.measure.rawValue, exercise: goal.exerciseID.map(name),
                                levels: goal.levels?.map(name), target: goal.target)
                      })
            },
            sessions: sessions.map { session in
                var shared = self.session(from: session, name: name, calendar: calendar)
                shared.watch = watchBySession[session.id].map(watch)
                shared.rotationAdjustments = rotation[session.id]?.map(ContextPack.RotationOutcome.init)
                return shared
            },
            exerciseTrends: trends(input, sessions: sessions, byID: byID, now: now, calendar: calendar),
            checkIns: input.checkIns.sorted { $0.day < $1.day }.map { checkIn in
                .init(date: checkIn.day.description, isSick: checkIn.isSick, energy: checkIn.energy,
                      soreness: checkIn.soreness, note: checkIn.note,
                      localizedPain: checkIn.localizedPain.map(ContextPack.LocalizedPainInfo.init))
            },
            dailyMetrics: input.dailyMetrics.sorted { $0.day < $1.day }.map(metrics),
            runs: input.runs.sorted { $0.startedAt < $1.startedAt }.map {
                run(from: $0.applying(input.profile?.timeTrialRuns ?? []),
                    pain: painReport(for: $0, in: input.profile), calendar: calendar)
            },
            today: input.today,
            rotationAdjustments: scheduleChanges.isEmpty ? nil : scheduleChanges,
            imports: [.init(format: PlanMessage.formatName, version: PlanMessage.currentVersion,
                            reference: PlanMessage.referenceURL, schema: PlanMessage.schemaURL,
                            validationGuide: PlanMessage.validationGuideURL)]
        )
    }

    // MARK: - Parts

    private static func rotationChange(
        _ adjustment: RotationAdjustment, calendar: Calendar
    ) -> ContextPack.RotationScheduleChange {
        let action: RotationAdjustment.Action
        let movedToDay: CalendarDay?
        var replacement: String?
        var displaced: String?
        switch adjustment.kind {
        case let .swap(from, target):
            action = .swapped
            movedToDay = adjustment.swapDay
            replacement = target
            displaced = from
        case let .postpone(days):
            action = .postponed
            movedToDay = adjustment.day.adding(days: days, calendar: calendar)
            displaced = adjustment.postponedSlotID
        }
        return .init(
            plannedDay: adjustment.day.description, movedToDay: movedToDay?.description,
            replacementSlotID: replacement, displacedSlotID: displaced,
            outcome: .init(.init(action: action, carryover: adjustment.carryover, reason: adjustment.reason))
        )
    }

    private static func athlete(
        _ profile: AthleteProfile?, routines: [Routine], today: CalendarDay, name: (UUID) -> String
    ) -> ContextPack.Athlete {
        let routineNames = Dictionary(routines.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        guard let profile else { return .init(declaredBlocks: []) }
        return .init(
            sex: profile.sex?.rawValue,
            birthYear: profile.birthYear,
            bodyMassKg: rounded(profile.bodyMassKg),
            maxHeartRate: rounded(profile.maxHeartRate),
            restingHeartRate: rounded(profile.restingHeartRate),
            cycleTracking: profile.cycleTracking == .off ? nil : profile.cycleTracking.rawValue,
            goal: profile.goal.map { goal in
                let schedule = goal.kind == .hybrid ? goal.scheduledRuns.sorted { $0.day < $1.day } : []
                return .init(
                    kind: goal.kind.rawValue, targetDate: goal.targetDate?.description,
                    priorityLifts: goal.priorityLifts.map(name),
                    running: goal.kind == .hybrid ? goal.running.map {
                        .init(distanceMeters: $0.distanceMeters, targetSeconds: $0.targetSeconds,
                              aimsForPainFree: $0.aimsForPainFree,
                              continuous: $0.requiresContinuousRunning ? true : nil)
                    } : nil,
                    priority: goal.kind == .hybrid && goal.effectivePriority != .balanced
                        ? goal.effectivePriority.rawValue : nil,
                    nextRun: schedule.first {
                        $0.day >= today && $0.completion == nil && !$0.isPostponed
                    }.map(runningEntry),
                    runningSchedule: schedule.isEmpty ? nil : schedule.map(runningEntry)
                )
            },
            declaredBlocks: profile.declaredBlocks.map { block($0, routineNames: routineNames, exerciseName: name) }
        )
    }

    /// A declared block as the context shares it, routines by name.
    static func block(
        _ block: TrainingBlock, routineNames: [UUID: String], exerciseName: (UUID) -> String?
    ) -> ContextPack.Block {
        let names = block.routineIDs.compactMap { routineNames[$0] }
        let extras = block.optionalRoutineIDs.compactMap { routineNames[$0] }
        let windows = (block.strengthWindows ?? []).compactMap { window -> PlanMessage.StrengthWindow? in
            guard routineNames[window.routineID] != nil else { return nil }
            return .init(routine: window.routineID.uuidString, occurrence: window.occurrence, week: window.week,
                         startDay: window.startDay, endDay: window.endDay)
        }
        let adjustments = block.weekAdjustments.compactMap { adjustment -> PlanMessage.WeekAdjustmentProposal? in
            let variants = adjustment.routineVariants?.compactMap { variant -> PlanMessage.RoutineVariantProposal? in
                guard variant.reason != .volumeExperiment, routineNames[variant.routineID] != nil else { return nil }
                let overrides = variant.exercises.compactMap { row -> PlanMessage.ExerciseOverrideProposal? in
                    guard let name = exerciseName(row.exerciseID) else { return nil }
                    return .init(exercise: name, workingSets: row.workingSets, reps: row.reps,
                                 targetRPE: row.targetRPE, omitted: row.omitted)
                }
                guard !overrides.isEmpty else { return nil }
                return .init(routine: variant.routineID.uuidString, reason: variant.reason.rawValue,
                             exercises: overrides)
            }
            if (variants ?? []).isEmpty, adjustment.setsMultiplier == nil, adjustment.rpeOffset == nil,
               adjustment.runDoseMultiplier == nil { return nil }
            return PlanMessage.WeekAdjustmentProposal(
                week: adjustment.week, setsMultiplier: adjustment.setsMultiplier, rpeOffset: adjustment.rpeOffset,
                runDoseMultiplier: adjustment.runDoseMultiplier, routineVariants: variants
            )
        }
        return .init(focus: block.focus.rawValue, start: block.start.description,
                     plannedWeeks: block.plannedWeeks, name: block.name, routines: names.isEmpty ? nil : names,
                     sessionsPerWeek: block.sessionsPerWeek, id: block.planKey,
                     minSessionsPerWeek: block.minSessionsPerWeek, maxSessionsPerWeek: block.maxSessionsPerWeek,
                     optionalRoutines: extras.isEmpty ? nil : extras,
                     weekAdjustments: adjustments.isEmpty ? nil : adjustments,
                     runSessions: block.runSessions.isEmpty ? nil : block.runSessions.map(runSession),
                     strengthWindows: windows.isEmpty ? nil : windows)
    }

    private static func runSession(_ session: TrainingBlock.RunSession) -> ContextPack.RunSession {
        let days = session.preferredWeekdays.compactMap { day in
            PlanImporter.weekdays.indices.contains(day - 1) ? PlanImporter.weekdays[day - 1] : nil
        }
        return ContextPack.RunSession(
            id: session.key, purpose: session.purpose.rawValue, durationMinutes: session.durationMinutes,
            distanceMeters: session.distanceMeters, prescription: session.prescription,
            required: session.isOptional ? false : nil, preferredDays: days.isEmpty ? nil : days,
            avoidDayAfterLowerBody: session.avoidsDayAfterLowerBody ? true : nil
        )
    }

    static func runningEntry(_ entry: PlannedRun) -> ContextPack.NextRun {
        ContextPack.NextRun(id: entry.id, day: entry.day.description, purpose: entry.purpose.rawValue,
                            durationMinutes: entry.durationMinutes, distanceMeters: entry.distanceMeters,
                            completed: entry.completion != nil, prescription: entry.prescription,
                            racePriority: entry.racePriority?.rawValue, originalDay: entry.originalDay?.description,
                            postponed: entry.postponed, optional: entry.optional)
    }

    private static func exerciseInfo(_ exercise: Exercise, settings: ProgressionSettings?) -> ContextPack.ExerciseInfo {
        .init(
            name: exercise.name,
            equipment: exercise.equipment.rawValue,
            primaryMuscles: exercise.primaryMuscles.map(\.rawValue).sorted(),
            secondaryMuscles: exercise.secondaryMuscles.isEmpty ? nil : exercise.secondaryMuscles.map(\.rawValue).sorted(),
            isCustom: exercise.isCustom ? true : nil,
            progression: settings.map { settings in
                .init(focus: settings.focus?.rawValue, scheme: scheme(settings.scheme),
                      incrementKg: settings.incrementKg, isMainLift: settings.isMainLift)
            }
        )
    }

    static func scheme(_ scheme: ProgressionScheme) -> ContextPack.Scheme {
        switch scheme {
        case let .doubleProgression(sets, minReps, maxReps, rpe):
            .init(type: "doubleProgression", sets: sets, minReps: minReps, maxReps: maxReps, targetRPE: rpe)
        case let .linearLoad(sets, reps, rpe):
            .init(type: "linearLoad", sets: sets, reps: reps, targetRPE: rpe)
        case let .repCycle(sets, blocks, rpe):
            .init(type: "repCycle", sets: sets, repBlocks: blocks, targetRPE: rpe)
        case let .rpeBased(sets, reps, rpe):
            .init(type: "rpeBased", sets: sets, reps: reps, targetRPE: rpe)
        }
    }

    public static func watch(_ recording: RecordedStrengthActivity) -> ContextPack.Watch {
        .init(
            source: recording.source.rawValue,
            averageHeartRate: recording.averageHeartRate.map { rounded($0, places: 0) },
            maxHeartRate: recording.maxHeartRate.map { rounded($0, places: 0) },
            trainingLoad: recording.trainingLoad.map { rounded($0, places: 1) },
            aerobicTrainingEffect: recording.aerobicTrainingEffect.map { rounded($0, places: 1) },
            anaerobicTrainingEffect: recording.anaerobicTrainingEffect.map { rounded($0, places: 1) }
        )
    }

    private static func session(
        from session: StrengthSession, name: (UUID) -> String, calendar: Calendar
    ) -> ContextPack.Session {
        .init(
            id: session.id.uuidString,
            date: CalendarDay(session.startedAt, calendar: calendar).description,
            startedAt: session.startedAt,
            durationSeconds: session.endedAt.map { rounded($0.timeIntervalSince(session.startedAt), places: 0) },
            name: session.name,
            focus: session.focus?.rawValue,
            source: session.source.rawValue,
            sessionRPE: session.sessionRPE,
            notes: session.notes,
            exercises: session.entries.map { entry in
                .init(exercise: name(entry.exerciseID), notes: entry.notes, sets: entry.sets.map { set in
                    .init(kind: set.kind == .working ? nil : set.kind.rawValue, weightKg: set.weightKg, reps: set.reps,
                          rpe: set.rpe, durationSeconds: set.durationSeconds, distanceMeters: set.distanceMeters,
                          differentExecutionStandard: set.differentExecutionStandard)
                }, countsForProgression: entry.countsForProgression ? nil : false)
            }
        )
    }

    private static func trends(
        _ input: ContextInput, sessions: [StrengthSession], byID: [UUID: Exercise], now: Date, calendar: Calendar
    ) -> [ContextPack.ExerciseTrend] {
        let history = input.earlierSessions + sessions
        let currentIDs = LiftStatus.currentExerciseIDs(
            sessions: history, routines: input.routines, profile: input.profile, now: now, calendar: calendar
        )
        // The same status the logger, Plan and Today give each lift (ADR-0035).
        let statuses = Dictionary(
            LiftStatus.assessAll(
                index: ExposureIndex(sessions: history), exercises: byID,
                stored: input.settings, routines: input.routines, now: now, calendar: calendar, profile: input.profile,
                symptomDays: input.symptomDays
            ).map { lift in
                let excludedStall = lift.isStalled && currentIDs?.contains(lift.exerciseID) == false
                return (lift.exerciseID, excludedStall ? ExerciseStatus.notEnoughData : lift.status)
            },
            uniquingKeysWith: { first, _ in first }
        )
        var seen = Set<UUID>()
        let ids = sessions.flatMap { $0.entries.map(\.exerciseID) }.filter { seen.insert($0).inserted }
        return ids.compactMap { id -> ContextPack.ExerciseTrend? in
            guard let exercise = byID[id] else { return nil }
            let inPeriod = ExerciseExposure.history(of: id, in: sessions)
            let status = statuses[id] ?? .notEnoughData
            let lastWeight = inPeriod.last?.workingWeightKg ?? 0
            return .init(
                exercise: exercise.name,
                exposures: inPeriod.count,
                status: statusName(status),
                lastWorkingWeightKg: lastWeight > 0 ? lastWeight : nil,
                estimatedOneRepMaxKg: inPeriod.compactMap { exposure in
                    exposure.bestEstimatedOneRepMax.map {
                        .init(
                            date: CalendarDay(exposure.date, calendar: calendar).description, kg: rounded($0, places: 1)
                        )
                    }
                }
            )
        }
        .sorted { $0.exercise < $1.exercise }
    }

    private static func statusName(_ status: ExerciseStatus) -> String {
        switch status {
        case .notEnoughData: "notEnoughData"
        case .progressing: "progressing"
        case .holding: "holding"
        case .stalled: "stalled"
        }
    }

    private static func metrics(_ day: DailyMetrics) -> ContextPack.Metrics {
        .init(
            date: day.day.description,
            source: day.sources.map(\.rawValue).sorted().joined(separator: ","),
            hrvMs: rounded(day.hrvNightlyAverageMs),
            hrvMetric: day.hrvMetric?.rawValue,
            hrvBaselineLowMs: rounded(day.hrvBaselineLowMs),
            hrvBaselineHighMs: rounded(day.hrvBaselineHighMs),
            restingHeartRate: rounded(day.restingHeartRate),
            sleepSeconds: rounded(day.sleepSeconds, places: 0),
            deepSleepSeconds: rounded(day.deepSleepSeconds, places: 0),
            remSleepSeconds: rounded(day.remSleepSeconds, places: 0),
            sleepScore: rounded(day.sleepScore),
            bodyBatteryHigh: rounded(day.bodyBatteryHigh),
            bodyBatteryLow: rounded(day.bodyBatteryLow),
            averageStress: rounded(day.averageStress),
            steps: day.steps,
            vo2Max: rounded(day.vo2Max),
            trainingReadiness: rounded(day.trainingReadiness),
            acuteLoad: rounded(day.acuteLoad),
            recoveryTimeHours: rounded(day.recoveryTimeHours),
            hrvNightlyHighMs: rounded(day.hrvNightlyHighMs),
            hrvStatus: day.hrvStatus,
            respirationRate: rounded(day.respirationRate),
            spo2Average: rounded(day.spo2Average),
            lightSleepSeconds: rounded(day.lightSleepSeconds, places: 0),
            awakeSeconds: rounded(day.awakeSeconds, places: 0),
            trainingStatus: day.trainingStatus
        )
    }

    /// The pain answers the athlete gave for `run`, from planned runs and from runs without a plan (#256).
    private static func painReport(for run: RunActivity, in profile: AthleteProfile?) -> ContextPack.RunPain? {
        guard let goal = profile?.goal else { return nil }
        let reports = goal.scheduledRuns.compactMap { $0.completion?.painReport } + goal.runPainReports
        guard let report = reports.first(where: { $0.matches(run) }),
              report.severityDuring != nil || report.severityAfter != nil || report.settledByMorning != nil
        else { return nil }
        return .init(
            severityDuring: report.severityDuring, severityAfter: report.severityAfter,
            settledByMorning: report.settledByMorning
        )
    }

    private static func run(
        from run: RunActivity, pain: ContextPack.RunPain?, calendar: Calendar
    ) -> ContextPack.Run {
        .init(
            date: CalendarDay(run.startedAt, calendar: calendar).description,
            startedAt: run.startedAt,
            name: run.name,
            source: run.source.rawValue,
            durationSeconds: rounded(run.durationSeconds, places: 0),
            distanceMeters: rounded(run.distanceMeters, places: 0),
            paceSecondsPerKm: rounded(run.paceSecondsPerKm, places: 0),
            averageHeartRate: rounded(run.averageHeartRate),
            maxHeartRate: rounded(run.maxHeartRate),
            elevationGainMeters: rounded(run.elevationGainMeters),
            trainingLoad: rounded(run.trainingLoad),
            aerobicTrainingEffect: rounded(run.aerobicTrainingEffect),
            anaerobicTrainingEffect: rounded(run.anaerobicTrainingEffect),
            movingDurationSeconds: rounded(run.movingDurationSeconds, places: 0),
            lapCount: run.lapCount,
            runningPaceSecondsPerKm: rounded(run.runningPaceSecondsPerKm, places: 0),
            longestContinuousRunMeters: run.runWalk.map { _ in rounded(run.longestContinuousRunMeters, places: 0) },
            runWalk: run.runWalk.map { split in
                ContextPack.RunWalk(running: split.running.map(part), walking: split.walking.map(part),
                                    standing: split.standing.map(part))
            },
            pain: pain,
            kind: run.kind?.rawValue,
            isTimeTrial: run.isTimeTrial,
            elapsedSeconds: run.elapsedSeconds,
            elevationLossMeters: run.elevationLossMeters
        )
    }

    private static func part(_ part: RunWalkSplits.Part) -> ContextPack.RunWalkPart {
        .init(distanceMeters: rounded(part.distanceMeters, places: 0),
              durationSeconds: rounded(part.durationSeconds, places: 0), segments: part.segments,
              longestSegmentMeters: rounded(part.longestSegmentMeters, places: 0),
              averageCadence: rounded(part.averageCadence, places: 0))
    }

    // MARK: - Helpers

    static func rounded(_ value: Double, places: Int = 1) -> Double {
        let factor = pow(10, Double(places))
        return (value * factor).rounded() / factor
    }

    static func rounded(_ value: Double?, places: Int = 1) -> Double? {
        value.map { rounded($0, places: places) }
    }
}
