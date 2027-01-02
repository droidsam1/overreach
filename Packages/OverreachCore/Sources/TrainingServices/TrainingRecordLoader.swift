import Analytics
import Domain
import Foundation

/// Whether today's check-in is authoritative. Missing voluntary input is distinct from an unreadable source.
public enum CheckInAvailability: Hashable, Sendable {
    case unconfigured
    case available
    case unavailable
}

/// Reads the inputs shared by Today and the context export. The export can extend the windows for its own rows.
public struct TrainingRecordLoader: Sendable {
    public static let historyDays = DeloadDetection.historyDays
    public static let cycleDays = 366

    let sources: SourceReader
    private let activity: [any ActivitySource]
    let checkIns: (any CheckInRepository)?
    let workouts: (any WorkoutRepository)?
    let exercises: (any ExerciseRepository)?
    let recordedStrength: (any RecordedStrengthSource)?
    let routines: (any RoutineRepository)?
    let progression: (any ProgressionSettingsRepository)?
    let cycle: (any CycleSource)?
    public let cycleLogs: (any CycleLogRepository)?

    public init(
        sources: [any MetricsSource], activity: [any ActivitySource], checkIns: (any CheckInRepository)?,
        workouts: (any WorkoutRepository)?, exercises: (any ExerciseRepository)?,
        recordedStrength: (any RecordedStrengthSource)?, routines: (any RoutineRepository)?,
        progression: (any ProgressionSettingsRepository)?, cycle: (any CycleSource)?,
        cycleLogs: (any CycleLogRepository)? = nil
    ) {
        self.sources = SourceReader(sources: sources)
        self.activity = activity
        self.checkIns = checkIns
        self.workouts = workouts
        self.exercises = exercises
        self.recordedStrength = recordedStrength
        self.routines = routines
        self.progression = progression
        self.cycle = cycle
        self.cycleLogs = cycleLogs
    }

    public struct Snapshot: Sendable {
        public let record: TrainingRecord
        public let walkOriginals: [WalkBout]
        public let runOriginals: [RunActivity]
        public let strengthOriginals: [RecordedStrengthActivity]
        public let metrics: SourceReading<[DailyMetrics]>
        public let metricsBySource: [DailyMetrics]
        public let allSessions: [StrengthSession]
        public let allCheckIns: [CheckIn]
        public let checkIn: CheckIn?
        public let checkInHistoryFailed: Bool
        public let sessionsConfigured: Bool
        public let currentCheckInAvailability: CheckInAvailability
        public let sessionsFailed: Bool
        public let settingsFailed: Bool
        public let localReadFailed: Bool
        /// A cardio or recorded-strength read failed, so an empty list does not mean no other training.
        public let otherTrainingReadFailed: Bool
        /// Nights and check-ins reaching back to `comparisonFrom`, for the personal observations only. The other
        /// fields keep their own windows, so asking for them changes nothing else.
        public let comparisonMetrics: [DailyMetrics]
        public let comparisonCheckIns: [CheckIn]
        public let cycleToday: CycleToday

        public func sleepTrainingTiming(
            resolvedRuns: [RunActivity], now: Date, calendar: Calendar = .current
        ) -> CircadianTiming.Report {
            SleepTrainingTiming.report(
                metrics: metrics.value, sessions: record.sessions, runs: resolvedRuns,
                recordings: record.recordings, now: now, calendar: calendar
            )
        }

        /// Guidance for today's localized pain report, read against the check-ins of the last 30 days (ADR-0051).
        public func localizedPainGuidance(calendar: Calendar = .current) -> LocalizedPainGuidance.Result? {
            LocalizedPainGuidance.evaluate(today: checkIn, history: allCheckIns, calendar: calendar)
        }

        public func weekReplan(
            profile: AthleteProfile?, now: Date, readinessSettings: ReadinessRules.Settings = .init(),
            unavailableDays: Set<CalendarDay> = [], calendar: Calendar = .current
        ) -> WeekReplanReview? {
            guard let profile, !sessionsFailed, currentCheckInAvailability != .unavailable else { return nil }
            let review = record.weekReplan(
                profile: profile, now: now, settings: readinessSettings,
                unavailableDays: unavailableDays, calendar: calendar
            )
            return review?.proposal.changes.isEmpty == true ? nil : review
        }

        public func assessment(
            profile: AthleteProfile?, now: Date, settings: ReadinessRules.Settings = .init(),
            calendar: Calendar = .current
        ) -> DailyAssessment {
            DailyAssessment(
                record: record, profile: profile, checkIn: checkIn, now: now,
                settings: settings, calendar: calendar, checkInAvailability: currentCheckInAvailability
            )
        }

        public func postMarathonReturn(
            profile: AthleteProfile?, now: Date, calendar: Calendar = .current
        ) -> PostMarathonReturn.Assessment? {
            record.postMarathonReturn(
                profile: profile, today: CalendarDay(now, calendar: calendar), now: now, calendar: calendar
            )
        }

        public func postMarathonReturnReview(
            profile: AthleteProfile?, now: Date, calendar: Calendar = .current
        ) -> PostMarathonReturnReview? {
            record.postMarathonReturnReview(
                profile: profile, today: CalendarDay(now, calendar: calendar), now: now, calendar: calendar
            )
        }
    }

    public func load(
        now: Date, profile: AthleteProfile?, exportFrom: CalendarDay? = nil,
        settings: ReadinessRules.Settings = .init(), activityMatchChoices: ActivityMatchChoices = .init(),
        calendar: Calendar = .current, diagnostics: DiagnosticTrace? = nil, comparisonFrom: CalendarDay? = nil
    ) async -> Snapshot {
        let today = CalendarDay(now, calendar: calendar)
        let stressStart = today.adding(days: -(RecoveryTrend.stressWindowDays - 1), calendar: calendar)
        let historyStart = today.adding(days: -Self.historyDays, calendar: calendar).startDate(in: calendar)
        let blockStart = PlanSchedule.runningBlock(profile?.declaredBlocks ?? [], today: today, calendar: calendar)?
            .start.startDate(in: calendar)
        let exportStart = exportFrom?.adding(days: -365, calendar: calendar).startDate(in: calendar)
        let recoveryStart: Date = profile?.countsBreaksAutomatically == true ? .distantPast : historyStart
        let sessionStart = min(historyStart, blockStart ?? historyStart, exportStart ?? historyStart)
        let sessionReadStart = min(sessionStart, recoveryStart)
        let metricsRange = ReadinessAssessment.historyRange(
            today: today, tracksCycle: cycle != nil && profile?.tracksNaturalCycle == true,
            settings: settings, calendar: calendar
        )

        let reporting = workouts as? any UnreadableRecordReporting
        async let damaged = try? reporting?.unreadableRecords()
        async let logged = try? workouts?.sessions(from: sessionReadStart, to: now)
        async let catalog = try? exercises?.allExercises()
        async let stored = try? progression?.allProgressionSettings()
        async let templates = try? routines?.allRoutines()
        // Read across midnight before matching. The assessment keeps its original input window.
        let activityStart = calendar.date(byAdding: .day, value: -1, to: recoveryStart) ?? recoveryStart
        async let runs = sources.runOriginals(from: activityStart, to: now)
        async let cardio = sources.readCardioActivities(from: historyStart, to: now)
        async let recordings = recordedStrength?.readStrengthActivities(from: activityStart, to: now)
        let metricsStart = min(metricsRange.lowerBound, exportFrom ?? today)
        let wideStart = min(metricsStart, comparisonFrom ?? today)
        async let allMetrics = sources.dailyMetricsBySource(in: wideStart...today)
        let painStart = today.adding(days: 1 - LocalizedPainGuidance.Settings().windowDays, calendar: calendar)
        let checkInStart = min(stressStart, painStart, today.adding(days: -27, calendar: calendar), exportFrom ?? today)
        async let checkIns = readCheckIns(in: min(checkInStart, comparisonFrom ?? today)...today)
        async let cycleContext = readCycle(profile: profile, today: today, calendar: calendar)
        async let cycleDay = readCycleToday(profile: profile, today: today, calendar: calendar)
        async let walks = readMovement(today: today, exportFrom: exportFrom, calendar: calendar)

        let wide = await allMetrics
        // A source read only further back for the comparisons; everything else keeps its own window.
        let reading = wideStart < metricsStart ? wide.filtered { $0.day >= metricsStart } : wide
        await diagnostics?.record(.trainingMetrics, reading.diagnosticOutcome(isEmpty: reading.value.isEmpty))
        let metrics = SourceReader.mergedDailyMetrics(reading)
        let historyMetrics = metrics.value.filter { metricsRange.contains($0.day) }
        let activity = await walks
        let walkOriginals = activity.flatMap(\.walks).filter {
            $0.durationSeconds.isFinite && $0.durationSeconds > 0 && $0.end <= now
        }
        let movementFirst = movementStart(today, calendar: calendar)
        let movement = Self.mergeMovement(
            history: historyMetrics, activity: activity.filter { $0.day >= movementFirst },
            walks: walkOriginals.filter { CalendarDay($0.start, calendar: calendar) >= movementFirst },
            calendar: calendar
        )
        let (sessions, exercises, progression, routines) = await (logged, catalog, stored, templates)
        let (runReading, recorded) = await (runs, recordings)
        let strength = recorded?.activities ?? []
        let cardioReading = await cardio
        await diagnostics?.record(.trainingRuns, runReading.diagnosticOutcome(isEmpty: runReading.value.isEmpty))

        let checkInReading = await checkIns
        await diagnostics?.record(.trainingCheckIn, checkInReading.outcome)
        let checkIn = checkInReading.current
        let wideCheckIns = checkInReading.history + (checkIn.map { [$0] } ?? [])
        let history = checkInReading.history.filter { $0.day >= checkInStart }
        let recent = history.filter { (stressStart...today).contains($0.day) } + (checkIn.map { [$0] } ?? [])
        let cycleToday = await cycleDay
        var record = TrainingRecord(
            sessions: (sessions ?? []).filter { $0.isCompleted(through: now) },
            exercises: exercises ?? [], settings: progression ?? [:], routines: routines ?? [],
            runs: RunDeduplication.resolve(runReading.value, choices: activityMatchChoices.runs)
                .activities(for: .derivedContribution).filter { $0.startedAt >= recoveryStart },
            runReadFailed: runReading.failed,
            recordings: StrengthActivityMatching.removingDuplicates(
                strength.filter { $0.startedAt >= recoveryStart }
            ),
            metrics: historyMetrics, checkIns: recent, activity: movement,
            cycle: await cycleContext, cardio: cardioReading.value
        )
        record.cycleSymptoms = cycleToday.symptoms
        record.symptomDays = cycleToday.symptomDays
        let unreadable = await damaged
        let reportingFailed = reporting != nil && unreadable == nil
        let sessionsFailed = (workouts != nil && sessions == nil) || reportingFailed || (unreadable?.sessions ?? 0) > 0
        let settingsFailed = self.progression != nil && progression == nil
        let historyFailed = sessionsFailed || settingsFailed || (self.exercises != nil && exercises == nil)
            || (self.routines != nil && routines == nil)
            || (unreadable?.exercises ?? 0) > 0 || (unreadable?.routines ?? 0) > 0
        await diagnostics?.record(.trainingHistory, Task.isCancelled ? .cancelled :
            historyFailed ? .failed(reason: .persistence) : .succeeded)

        return Snapshot(
            record: record, walkOriginals: walkOriginals,
            runOriginals: runReading.value, strengthOriginals: strength,
            metrics: metrics, metricsBySource: reading.value,
            allSessions: (sessions ?? []).filter { $0.startedAt >= sessionStart },
            allCheckIns: history + (checkIn.map { [$0] } ?? []), checkIn: checkIn,
            checkInHistoryFailed: checkInReading.historyFailed,
            sessionsConfigured: workouts != nil,
            currentCheckInAvailability: checkInReading.currentAvailability,
            sessionsFailed: sessionsFailed, settingsFailed: settingsFailed,
            localReadFailed: sessionsFailed || settingsFailed || (self.exercises != nil && exercises == nil)
                || (self.routines != nil && routines == nil)
                || (unreadable?.exercises ?? 0) > 0 || (unreadable?.routines ?? 0) > 0,
            otherTrainingReadFailed: cardioReading.failed || recorded?.failed == true,
            comparisonMetrics: SourceReader.mergedDailyMetrics(wide).value,
            comparisonCheckIns: wideCheckIns, cycleToday: cycleToday
        )
    }

    /// The readiness Today shows for `now`, from the same reads and rule (ADR-0035). For screens that only need the
    /// light and its reasons, such as the plan follow-up.
    public func readiness(
        now: Date, profile: AthleteProfile, settings: ReadinessRules.Settings = .init(), calendar: Calendar = .current
    ) async -> Readiness {
        await load(now: now, profile: profile, settings: settings, calendar: calendar)
            .assessment(profile: profile, now: now, settings: settings, calendar: calendar).readiness
    }

    /// Plan already read the training log. Read only the recovery inputs needed for the same answer as Today.
    public func weekReplan(
        profile: AthleteProfile, now: Date, sessions: [StrengthSession],
        runReading: SourceReading<[RunDeduplication.CombinedRun]>, unavailableDays: Set<CalendarDay> = [],
        calendar: Calendar = .current
    ) async -> WeekReplanReview? {
        guard let goal = profile.goal, !runReading.failed,
              !goal.scheduledRuns.isEmpty || !goal.scheduledStrength.isEmpty else { return nil }
        let today = CalendarDay(now, calendar: calendar)
        let stressStart = today.adding(days: 1 - RecoveryTrend.stressWindowDays, calendar: calendar)
        let metricsRange = ReadinessAssessment.historyRange(
            today: today, tracksCycle: cycle != nil && profile.tracksNaturalCycle, calendar: calendar
        )
        async let metrics = sources.readDailyMetrics(in: metricsRange)
        async let checkIns = readCheckIns(in: stressStart...today)
        async let cycleContext = readCycle(profile: profile, today: today, calendar: calendar)
        let checkInReading = await checkIns
        guard checkInReading.currentAvailability != .unavailable else { return nil }
        let history = checkInReading.history
        let checkIn = checkInReading.current
        var record = await TrainingRecord(
            sessions: sessions, exercises: [], settings: [:], runs: runReading.value.map(\.activity),
            metrics: metrics.value, checkIns: history + (checkIn.map { [$0] } ?? []),
            cycle: cycleContext
        )
        record.cycleSymptoms = await readCycleToday(profile: profile, today: today, calendar: calendar).symptoms
        return record.weekReplan(
            profile: profile, now: now, settings: .init(),
            unavailableDays: unavailableDays, calendar: calendar
        )
    }

    private struct CheckInReading {
        let history: [CheckIn]
        let current: CheckIn?
        let historyFailed: Bool
        let currentAvailability: CheckInAvailability

        var outcome: DiagnosticOutcome {
            if Task.isCancelled { return .cancelled }
            if historyFailed {
                return currentAvailability == .available
                    ? .usedFallback(reason: .persistence) : .failed(reason: .persistence)
            }
            if currentAvailability == .unconfigured { return .empty }
            return current == nil && history.isEmpty ? .empty : .succeeded
        }
    }

    private func readCheckIns(in range: ClosedRange<CalendarDay>) async -> CheckInReading {
        guard let checkIns else {
            return CheckInReading(history: [], current: nil, historyFailed: false, currentAvailability: .unconfigured)
        }
        let today = range.upperBound
        let stored: [CheckIn]?
        do {
            stored = try await checkIns.checkIns(in: range)
        } catch {
            stored = nil
        }
        let entries = stored ?? []
        let history = entries.filter { $0.day < today && range.contains($0.day) }
        if let current = entries.last(where: { $0.day == today }) {
            return CheckInReading(
                history: history, current: current, historyFailed: false, currentAvailability: .available
            )
        }
        if stored != nil {
            return CheckInReading(
                history: history, current: nil, historyFailed: false, currentAvailability: .available
            )
        }
        let current: CheckIn?
        let currentReadSucceeded: Bool
        do {
            current = try await checkIns.checkIn(for: today)
            currentReadSucceeded = true
        } catch {
            current = nil
            currentReadSucceeded = false
        }
        return CheckInReading(
            history: history, current: current.flatMap { $0.day == today ? $0 : nil }, historyFailed: true,
            currentAvailability: currentReadSucceeded && (current == nil || current?.day == today)
                ? .available : .unavailable
        )
    }

    private func readCycle(profile: AthleteProfile?, today: CalendarDay, calendar: Calendar) async -> CycleContext? {
        guard let profile, profile.tracksNaturalCycle, let cycle else { return nil }
        let range = today.adding(days: -Self.cycleDays, calendar: calendar)...today
        let start = min(range.lowerBound, profile.contraceptionStopDay ?? range.lowerBound)
        guard let reading = try? await cycle.cycleReading(in: start...today) else { return nil }
        let history = CycleHistory(
            events: reading.events, pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay, isComplete: reading.isComplete,
            on: today, calendar: calendar
        )
        let events = history.cycleEvents.filter { range.contains($0.day) }
        // Without the log the phase is still counted from period dates.
        let logs = (try? await cycleLogs?.cycleLogs(in: range)) ?? []
        return CycleContext(
            mode: profile.cycleTracking, events: events, logs: logs, isComplete: reading.isComplete
        )
    }

    private func movementStart(_ today: CalendarDay, calendar: Calendar) -> CalendarDay {
        today.adding(
            days: Workload.usualStartOffset - EverydayMovement.Settings().baselineDays, calendar: calendar
        )
    }

    private func readMovement(
        today: CalendarDay, exportFrom: CalendarDay?, calendar: Calendar
    ) async -> [DailyActivity] {
        let start = min(movementStart(today, calendar: calendar), exportFrom ?? today)
        var readings: [DailyActivity] = []
        for source in activity {
            readings += (try? await source.dailyActivity(in: start...today)) ?? []
        }
        return readings.filter { (start...today).contains($0.day) }
    }

    private static func mergeMovement(
        history: [DailyMetrics], activity: [DailyActivity], walks: [WalkBout], calendar: Calendar
    ) -> [DailyActivity] {
        let walksByDay = Dictionary(grouping: EverydayMovement.removingDuplicateWalks(walks)) {
            CalendarDay($0.start, calendar: calendar)
        }
        var steps: [CalendarDay: Int] = [:]
        for entry in activity.reversed() { steps[entry.day] = entry.steps ?? steps[entry.day] }
        for entry in history { steps[entry.day] = entry.steps ?? steps[entry.day] }
        let days = Set(steps.keys).union(walksByDay.keys)
        return days.sorted().map { DailyActivity(day: $0, steps: steps[$0], walks: walksByDay[$0] ?? []) }
    }
}

private extension SourceReading where Value == [DailyMetrics] {
    func filtered(_ included: (DailyMetrics) -> Bool) -> Self {
        SourceReading(value: value.filter(included), readSources: readSources, failures: failures)
    }
}

private extension SourceReading {
    func diagnosticOutcome(isEmpty: Bool) -> DiagnosticOutcome {
        if Task.isCancelled { return .cancelled }
        if failed { return didRead ? .partial : .failed(reason: .unavailable) }
        return isEmpty ? .empty : .succeeded
    }
}
