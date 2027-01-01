import Analytics
import Domain
import Foundation

/// The whole record the personal cycle patterns are read from (S11), not the windows of the daily assessment.
public struct CyclePatternHistory: Sendable {
    let record: CycleContrasts.Record
    let covariates: CycleAdjustment.Covariates
    let history: CycleHistory
    let mode: CycleTrackingMode
    let pregnancyOrBreastfeeding: Bool

    /// One pattern per outcome, in the order of the outcomes.
    public func patterns(calendar: Calendar = .current) async -> [CyclePattern.Pattern] {
        let observations = CycleContrasts.observations(record, calendar: calendar)
        return CycleContrasts.Outcome.allCases.map { outcome in
            CyclePattern.pattern(
                of: observations[outcome] ?? [], outcome: outcome, covariates: covariates, history: history,
                mode: mode, pregnancyOrBreastfeeding: pregnancyOrBreastfeeding, calendar: calendar
            )
        }
    }
}

extension TrainingRecordLoader {
    /// Heuristic: the step between the windows that reach deload detection back over the whole record. Half its
    /// own window, so that a break across a window edge is still seen.
    private static let deloadStepDays = DeloadDetection.historyDays / 2

    private struct Training {
        var sessions: [StrengthSession] = []
        var exercises: [UUID: Exercise] = [:]
        var routines: [Routine] = []
        var settings: [UUID: ProgressionSettings] = [:]
        var runs: [RunActivity] = []
        var recordings: [RecordedStrengthActivity] = []
        var checkIns: [CheckIn] = []
        var metrics: [DailyMetrics] = []
    }

    /// - Parameter cachedRunWeather: stored weather only, no request (ADR-0058).
    /// - Returns: `nil` when any read failed, so that nothing is concluded from part of the record.
    public func cyclePatternHistory(
        profile: AthleteProfile, now: Date, runChoices: [RunMatchPair: RunMatchChoice] = [:],
        calendar: Calendar = .current,
        cachedRunWeather: @Sendable (RunActivity) async -> WeatherHour? = { _ in nil }
    ) async -> CyclePatternHistory? {
        let today = CalendarDay(now, calendar: calendar)
        guard let (history, logs) = await patternCycle(profile: profile, today: today, calendar: calendar),
              let training = await patternTraining(
                profile: profile, now: now, firstStart: history.starts.first,
                runChoices: runChoices, calendar: calendar
              )
        else { return nil }
        let deloads = Self.deloads(training, profile: profile, today: today, calendar: calendar)
        var temperatures: [String: Double] = [:]
        for run in training.runs where run.kind != .treadmill {
            guard !Task.isCancelled else { return nil }
            temperatures[run.id] = await cachedRunWeather(run)?.temperatureCelsius
        }
        let goal = profile.goal
        let reports = (goal?.scheduledRuns.compactMap { $0.completion?.painReport } ?? [])
            + (goal?.runPainReports ?? [])
        let races = (goal?.scheduledRuns ?? []).filter { $0.purpose == .race && !$0.isPostponed }.map(\.day)
        return CyclePatternHistory(
            record: CycleContrasts.Record(
                sessions: training.sessions, runs: training.runs, checkIns: training.checkIns,
                painReports: reports, deloads: deloads,
                competitionDays: Set(races + [goal?.targetDate].compactMap { $0 }),
                metrics: training.metrics, logs: logs
            ),
            covariates: CycleAdjustment.Covariates(
                blocks: profile.declaredBlocks, deloads: deloads,
                loads: Self.loads(training, profile: profile, today: today, calendar: calendar),
                metrics: training.metrics, temperatures: temperatures
            ),
            history: history, mode: profile.cycleTracking,
            pregnancyOrBreastfeeding: profile.isPregnantOrBreastfeeding
        )
    }

    private func patternCycle(
        profile: AthleteProfile, today: CalendarDay, calendar: Calendar
    ) async -> (CycleHistory, [CycleDayLog])? {
        guard let cycleLogs else { return nil }
        let range = today.adding(days: -Self.cycleYears * 366, calendar: calendar)...today
        guard let logs = try? await cycleLogs.cycleLogs(in: range) else { return nil }
        let reading: CycleReading
        if let cycle {
            guard let found = try? await cycle.cycleReading(in: range), found.isComplete else { return nil }
            reading = found
        } else {
            reading = CycleReading(events: CycleLogMerge.events(health: [], logs: logs))
        }
        let history = CycleHistory(
            events: reading.events, logs: logs, pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay,
            on: today, calendar: calendar
        )
        return (history, logs)
    }

    private func patternTraining(
        profile: AthleteProfile, now: Date, firstStart: CalendarDay?,
        runChoices: [RunMatchPair: RunMatchChoice], calendar: Calendar
    ) async -> Training? {
        var training = Training()
        let today = CalendarDay(now, calendar: calendar)
        do {
            training.sessions = try await workouts?.sessions(from: .distantPast, to: now) ?? []
            training.exercises = Dictionary(
                (try await exercises?.allExercises() ?? []).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            training.routines = try await routines?.allRoutines() ?? []
            training.settings = try await progression?.allProgressionSettings() ?? [:]
            if let reporting = workouts as? any UnreadableRecordReporting {
                let unreadable = try await reporting.unreadableRecords()
                guard unreadable.sessions == 0 else { return nil }
            }
            let allDays = today.adding(days: -Self.cycleYears * 366, calendar: calendar)...today
            training.checkIns = try await checkIns?.checkIns(in: allDays) ?? []
        } catch {
            return nil
        }
        training.sessions = training.sessions.filter { $0.isCompleted(through: now) }

        let runReading = await sources.runOriginals(from: .distantPast, to: now)
        let recorded = await recordedStrength?.readStrengthActivities(from: .distantPast, to: now)
        // Nights before the first period start are in no cycle.
        let metricsStart = firstStart?.adding(days: -CycleAdjustment.loadDays, calendar: calendar) ?? today
        let metrics = await sources.readDailyMetrics(in: metricsStart...today)
        guard !runReading.failed, !metrics.failed, recorded?.failed != true, !Task.isCancelled else { return nil }

        let originals = Dictionary(
            runReading.value.map { ("\($0.source.rawValue):\($0.id)", $0) }, uniquingKeysWith: { first, _ in first }
        )
        // Each kept run as its own source recorded it: values of different devices are never pooled.
        training.runs = RunDeduplication.resolve(runReading.value, choices: runChoices)
            .activities(for: .derivedContribution)
            .compactMap { originals["\($0.source.rawValue):\($0.id)"] }
        training.recordings = StrengthActivityMatching.removingDuplicates(recorded?.activities ?? [])
        training.metrics = metrics.value
        return training
    }

    private static func loads(
        _ training: Training, profile: AthleteProfile, today: CalendarDay, calendar: Calendar
    ) -> [SessionLoad] {
        let record = TrainingRecord(
            sessions: training.sessions, exercises: [], settings: [:], runs: training.runs,
            metrics: training.metrics.filter { $0.day >= today.adding(days: -27, calendar: calendar) }
        )
        return Workload.sessionLoads(
            strength: training.sessions, runs: training.runs,
            reserve: record.heartRateReserve(profile: profile, today: today, calendar: calendar),
            runEffortReports: profile.runEffortReports,
            in: today.adding(days: -cycleYears * 366, calendar: calendar)...today, calendar: calendar
        )
    }

    /// Accepted deloads and the detected periods that need no confirmation. Detection looks one year back, so it
    /// runs again from earlier days until it reaches the first recorded training.
    private static func deloads(
        _ training: Training, profile: AthleteProfile, today: CalendarDay, calendar: Calendar
    ) -> [ClosedRange<CalendarDay>] {
        let dates = training.sessions.map(\.startedAt) + training.runs.map(\.startedAt)
        let earliest = dates.min().map { CalendarDay($0, calendar: calendar) } ?? today
        var found: Set<ClosedRange<CalendarDay>> = []
        var anchor = today
        repeat {
            // From an earlier day, what came later is not yet known.
            let end = anchor == today ? Date.distantFuture : anchor.startDate(in: calendar)
            let periods = DeloadDetection.periods(
                sessions: training.sessions.filter { $0.startedAt < end },
                runs: training.runs.filter { $0.startedAt < end }, profile: profile,
                routines: training.routines, exercises: training.exercises, settings: training.settings,
                recordings: training.recordings.filter { $0.startedAt < end }, today: anchor, calendar: calendar
            )
            for period in periods where !period.needsConfirmation && period.start <= period.end {
                found.insert(period.start...period.end)
            }
            anchor = anchor.adding(days: -deloadStepDays, calendar: calendar)
        } while anchor > earliest
        for deload in profile.deloads where deload.days > 0 {
            found.insert(deload.start...deload.start.adding(days: deload.days - 1, calendar: calendar))
        }
        return found.sorted { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }
    }
}
