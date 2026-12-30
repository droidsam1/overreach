import Analytics
import Domain
import Foundation

extension TrainingRecordLoader.Snapshot {
    public typealias RunWeather = @Sendable (RunActivity) async -> WeatherHour?

    private struct Window {
        let now: Date
        let today: CalendarDay
        let start: CalendarDay
        let split: CalendarDay
        let calendar: Calendar
        let blocks: [TrainingBlock]
    }

    /// `cachedRunWeather` must answer from stored weather only: these comparisons make no request (ADR-0058).
    /// Returns nil when cancelled, so a partial comparison is never shown.
    public func retrospectiveObservations(
        profile: AthleteProfile?, runResolution: RunMatchResolution, now: Date, calendar: Calendar = .current,
        verified: VerifiedComparisonContext = .init(), cachedRunWeather: RunWeather = { _ in nil }
    ) async -> RetrospectiveObservations? {
        let today = CalendarDay(now, calendar: calendar)
        let window = Window(
            now: now, today: today, start: today.adding(days: -89, calendar: calendar),
            split: today.adding(days: -RetrospectiveObservations.recentDays, calendar: calendar), calendar: calendar,
            blocks: profile?.declaredBlocks ?? []
        )
        let runs = runResolution.activities(for: .derivedContribution).filter { $0.startedAt <= now }
        let running = await runningOutcome(
            profile: profile, runs: runs, window: window, weather: cachedRunWeather
        )
        guard !Task.isCancelled else { return nil }
        return RetrospectiveObservations(entries: [
            .init(series: .lifting, outcome: liftingOutcome(verified.lifting, window: window)),
            .init(series: .running, outcome: running),
            .init(series: .recovery, outcome: recoveryOutcome(verified.recovery, runs: runs, window: window))
        ])
    }

    private var comparisonReadFailed: Bool {
        sessionsFailed || checkInHistoryFailed || metrics.failed
    }

    // MARK: Lifting

    private func liftingOutcome(
        _ observations: [LiftingReadinessComparison.Observation], window: Window
    ) -> RetrospectiveObservations.Outcome {
        if comparisonReadFailed { return .absent(.readFailed) }
        if record.sessions.isEmpty { return .absent(.noHistory) }
        if observations.isEmpty { return .absent(.contextNotRecorded) }
        guard let source = sleepSource(window) else { return .absent(.noSleepTimes) }
        let settings = WeeklySleep.Settings()
        let result = LiftingReadinessComparison.evaluate(
            observations,
            contract: .init(
                signal: .sleepHours, source: source.rawValue, exposed: 0...settings.shortHours.nextDown,
                reference: settings.guidanceHours...settings.maximumHours
            ),
            through: window.now, split: window.split.startDate(in: window.calendar), calendar: window.calendar
        )
        func period(_ part: LiftingReadinessComparison.Result) -> RetrospectiveObservations.Period? {
            guard let dates = part.dates, let median = part.repDifferences.median,
                  let range = part.repDifferences.range else { return nil }
            let days = CalendarDay(dates.lowerBound, calendar: window.calendar)
                ... CalendarDay(dates.upperBound, calendar: window.calendar)
            return .init(
                dates: days, pairs: part.repDifferences.count, median: median, spread: range,
                directions: part.repDirections
            )
        }
        guard result.hasMinimumRepPairs, let earlier = period(result.discovery),
              let recent = period(result.heldOut)
        else {
            return .absent(.tooFewPairs(
                earlier: result.discovery.repDifferences.count, recent: result.heldOut.repDifferences.count
            ))
        }
        return consistent([.init(measure: .liftingReps, earlier: earlier, recent: recent)])
    }

    // MARK: Running

    private func runningOutcome(
        profile: AthleteProfile?, runs: [RunActivity], window: Window, weather: RunWeather
    ) async -> RetrospectiveObservations.Outcome {
        guard let profile, !comparisonReadFailed, !record.runReadFailed,
              currentCheckInAvailability != .unavailable else { return .absent(.readFailed) }
        let recent = runs.filter { CalendarDay($0.startedAt, calendar: window.calendar) >= window.start }
        if recent.isEmpty { return .absent(.noHistory) }
        if profile.usesCyclePhase { return .absent(.cyclePhase) }
        let confirmed = confirmedRuns(recent, reports: profile.runEffortReports)
        if confirmed.isEmpty { return .absent(.contextNotRecorded) }
        guard let source = sleepSource(window) else { return .absent(.noSleepTimes) }

        let (observations, skipped) = await runningObservations(
            confirmed, runs: runs, source: source, window: window, weather: weather
        )
        let settings = WeeklySleep.Settings()
        let result = RunningRecoveryComparison.evaluate(
            observations,
            contract: .init(
                anchor: .effort, signal: .sleepHours, source: source.rawValue,
                exposed: 0...settings.shortHours.nextDown,
                reference: settings.guidanceHours...settings.maximumHours
            ),
            through: window.now, split: window.split, calendar: window.calendar
        )
        func period(_ part: RunningRecoveryComparison.Result) -> RetrospectiveObservations.Period? {
            guard let dates = part.dates, let spread = part.speedDifferences else { return nil }
            return .init(
                dates: dates, pairs: part.pairs, median: spread.median, spread: spread.range,
                directions: part.directions
            )
        }
        guard let earlier = period(result.discovery), let latest = period(result.heldOut) else {
            return .absent(.tooFewPairs(
                earlier: result.discovery.pairs, recent: result.heldOut.pairs, skipped: skipped
            ))
        }
        return consistent([.init(measure: .runningSpeed, earlier: earlier, recent: latest)])
    }

    private func runningObservations(
        _ confirmed: [(RunActivity, RunEffortReport)], runs: [RunActivity], source: DataSourceKind,
        window: Window, weather: RunWeather
    ) async -> ([RunningRecoveryComparison.Observation], RetrospectiveObservations.SkippedRuns) {
        let readings = sleepReadings(from: source)
        var observations: [RunningRecoveryComparison.Observation] = []
        var skipped = RetrospectiveObservations.SkippedRuns()
        for (run, report) in confirmed {
            guard !Task.isCancelled else { break }
            let hour = run.kind == .treadmill ? nil : await weather(run)
            let day = CalendarDay(run.startedAt, calendar: window.calendar)
            let block = PlanSchedule.runningBlock(window.blocks, today: day, calendar: window.calendar)
            let ruledOut = exclusion(run, on: day, among: runs, calendar: window.calendar)
            if let ruledOut {
                skipped[keyPath: ruledOut] += 1
            } else if run.kind != .treadmill, hour?.temperatureCelsius == nil {
                skipped.noTemperature += 1
            }
            observations.append(.init(
                run: run, report: report,
                context: .init(
                    // The recording source stands in for the sensor: the app does not know the device.
                    route: report.easyRunProtocol ?? "", sensorID: run.source.rawValue,
                    // Heuristic: runs outside any declared block share one "undeclared" phase.
                    phase: block.map { "\($0.start)" } ?? "undeclared"
                ),
                contextEligible: ruledOut == nil,
                temperatureCelsius: hour?.temperatureCelsius, humidityPercent: hour?.humidityPercent,
                readings: readings.filter { $0.day == day }
            ))
        }
        return (observations, skipped)
    }

    private func sleepReadings(from source: DataSourceKind) -> [RunningRecoveryComparison.Reading] {
        metrics.value.compactMap { day in
            guard day.sleepOrigin == source, let seconds = day.sleepSeconds, let end = day.sleepEnd else {
                return nil
            }
            return .init(
                signal: .sleepHours, value: seconds / 3_600, day: day.day, availableAt: end,
                source: source.rawValue
            )
        }
    }

    /// Runs with a route name, a rating and both comparability answers, as the copy the answer was saved for.
    private func confirmedRuns(
        _ runs: [RunActivity], reports: [RunEffortReport]
    ) -> [(RunActivity, RunEffortReport)] {
        reports.compactMap { report in
            guard report.easyRunProtocol != nil, report.validRPE != nil, report.conditionsComparable == true,
                  report.progressionComparable == true, report.matchingIndex(in: runs) != nil
            else { return nil }
            let original = runOriginals.first { $0.source == report.source && $0.id == report.activityID }
            return original.map { ($0, report) }
        }
    }

    /// Why a run cannot take part: it needs a check-in that day without illness, pain, warning signs, a named
    /// deviation cause or high stress, and no earlier training that day. Nil when it can.
    private func exclusion(
        _ run: RunActivity, on day: CalendarDay, among runs: [RunActivity], calendar: Calendar
    ) -> WritableKeyPath<RetrospectiveObservations.SkippedRuns, Int>? {
        guard let checkIn = allCheckIns.last(where: { $0.day == day }) else { return \.noCheckIn }
        guard !checkIn.isSick, checkIn.exerciseWarningSigns != true, checkIn.localizedPain == nil,
              checkIn.legResponse != .limited, checkIn.deviationCause?.isExplanation != true,
              checkIn.reportsLifeStress != true else { return \.checkInRuledOut }
        func earlierToday(_ start: Date) -> Bool {
            start < run.startedAt && CalendarDay(start, calendar: calendar) == day
        }
        // A second copy of this run starts within a few minutes; only clearly separate runs compete.
        let trained = record.sessions.contains { earlierToday($0.startedAt) }
            || record.recordings.contains { earlierToday($0.startedAt) }
            || runs.contains { earlierToday($0.startedAt) && run.startedAt.timeIntervalSince($0.startedAt) > 600 }
            || record.cardio.contains { earlierToday($0.startedAt) }
        return trained ? \.trainedEarlier : nil
    }

    // MARK: Recovery

    private func recoveryOutcome(
        _ days: [PersonalRecoveryResponse.Day], runs: [RunActivity], window: Window
    ) -> RetrospectiveObservations.Outcome {
        if comparisonReadFailed || record.runReadFailed { return .absent(.readFailed) }
        if record.sessions.isEmpty && runs.isEmpty { return .absent(.noHistory) }
        if days.isEmpty { return .absent(.contextNotRecorded) }
        // Prespecified: overnight RMSSD, first night after training.
        let result = PersonalRecoveryResponse.compare(
            days: days, before: window.today, split: window.split, lag: 1, metric: .overnightRMSSD,
            calendar: window.calendar
        )
        func finding(
            _ value: PersonalRecoveryResponse.Replicated?, _ measure: RetrospectiveObservations.Measure
        ) -> RetrospectiveObservations.Finding? {
            guard let value else { return nil }
            func period(_ part: PersonalRecoveryResponse.Summary) -> RetrospectiveObservations.Period {
                .init(dates: part.dates, pairs: part.count, median: part.medianDifference,
                      spread: part.lowerQuartile...part.upperQuartile, directions: part.directions)
            }
            return .init(measure: measure, earlier: period(value.discovery), recent: period(value.heldOut))
        }
        let findings = [
            finding(result.runs, .hrvAfterRuns), finding(result.heavyLegs, .hrvAfterHeavyLegs)
        ].compactMap { $0 }
        if findings.isEmpty { return .absent(.tooFewPairs(earlier: nil, recent: nil)) }
        return consistent(findings)
    }

    // MARK: Shared

    /// A difference is shown only when most matched pairs fall on the same side of zero in both periods.
    private func consistent(
        _ findings: [RetrospectiveObservations.Finding]
    ) -> RetrospectiveObservations.Outcome {
        let clear = findings.filter { finding in
            let earlier = direction(finding.earlier)
            return earlier != 0 && earlier == direction(finding.recent)
        }
        return clear.isEmpty ? .absent(.inconsistent) : .observed(clear)
    }

    private func direction(_ period: RetrospectiveObservations.Period) -> Int {
        RetrospectiveObservations.direction(of: period.directions, pairs: period.pairs)
    }

    /// The source of the latest timed night. Another source is a separate series and is not pooled.
    private func sleepSource(_ window: Window) -> DataSourceKind? {
        metrics.value.filter { $0.day >= window.start && $0.day <= window.today && $0.sleepEnd != nil }
            .max { $0.day < $1.day }?.sleepOrigin
    }
}
