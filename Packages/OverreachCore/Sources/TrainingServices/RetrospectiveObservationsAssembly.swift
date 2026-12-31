import Analytics
import Domain
import Foundation

extension TrainingRecordLoader.Snapshot {
    public typealias RunWeather = @Sendable (RunActivity) async -> WeatherHour?

    private struct Span {
        /// The end of the window's last day.
        let cutoff: Date
        let start: CalendarDay
        let end: CalendarDay
        let split: CalendarDay
        let calendar: Calendar
        let blocks: [TrainingBlock]
        /// Pain answers about single runs, with or without a planned entry.
        let painReports: [RunPainReport]
        /// Older runs may have lost their pain answer from the capped store; nil while it has lost none.
        let painKnownFrom: Date?

        func contains(_ date: Date) -> Bool {
            (start...end).contains(CalendarDay(date, calendar: calendar))
        }
    }

    /// Why runs were rejected, by "source:id": their context, and what was wrong with the night before them.
    private struct RunReasons {
        var ruledOut: [String: RetrospectiveObservations.SkipReason] = [:]
        var night: [String: RetrospectiveObservations.SkipReason] = [:]
    }

    /// `cachedRunWeather` must answer from stored weather only: these comparisons make no request (ADR-0058).
    /// Returns nil when cancelled, so a partial comparison is never shown.
    public func retrospectiveObservations(
        profile: AthleteProfile?, runResolution: RunMatchResolution, now: Date, calendar: Calendar = .current,
        verified: VerifiedComparisonContext = .init(), cachedRunWeather: RunWeather = { _ in nil }
    ) async -> RetrospectiveObservations? {
        let quarter = RetrospectiveObservations.Window(now: now, calendar: calendar)
        let dayAfter = quarter.last.adding(days: 1, calendar: calendar).startDate(in: calendar)
        let stored = profile?.goal?.runPainReports ?? []
        let span = Span(
            cutoff: dayAfter.addingTimeInterval(-1), start: quarter.first, end: quarter.last,
            split: quarter.last.adding(days: -RetrospectiveObservations.recentDays, calendar: calendar),
            calendar: calendar, blocks: profile?.declaredBlocks ?? [],
            painReports: (profile?.goal?.scheduledRuns.compactMap { $0.completion?.painReport } ?? []) + stored,
            painKnownFrom: stored.count >= RunPainReport.keptCount ? stored.map(\.startedAt).min() : nil
        )
        let marks = profile?.timeTrialRuns ?? []
        let runs = runResolution.activities(for: .derivedContribution).filter { span.contains($0.startedAt) }
            .map { $0.applying(marks) }
        let running = await runningOutcome(profile: profile, runs: runs, window: span, weather: cachedRunWeather)
        guard !Task.isCancelled else { return nil }
        return RetrospectiveObservations(window: quarter, entries: [
            .init(series: .lifting, outcome: liftingOutcome(verified.lifting, window: span)),
            .init(series: .running, outcome: running),
            .init(series: .recovery, outcome: recoveryOutcome(verified.recovery, runs: runs, window: span))
        ])
    }

    private var comparisonReadFailed: Bool {
        sessionsFailed || checkInHistoryFailed || metrics.failed || otherTrainingReadFailed
    }

    // MARK: Lifting

    private func liftingOutcome(
        _ observations: [LiftingReadinessComparison.Observation], window: Span
    ) -> RetrospectiveObservations.Outcome {
        if comparisonReadFailed { return .absent(.readFailed) }
        if !hasStrength(in: window) { return .absent(.noHistory) }
        if observations.isEmpty { return .absent(.contextNotRecorded) }
        guard let source = sleepSource(window) else { return .absent(.noSleepTimes) }
        let settings = WeeklySleep.Settings()
        let result = LiftingReadinessComparison.evaluate(
            observations,
            contract: .init(
                signal: .sleepHours, source: source.rawValue, exposed: 0...settings.shortHours.nextDown,
                reference: settings.guidanceHours...settings.maximumHours
            ),
            through: window.cutoff, split: window.split.startDate(in: window.calendar), calendar: window.calendar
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
        profile: AthleteProfile?, runs: [RunActivity], window: Span, weather: RunWeather
    ) async -> RetrospectiveObservations.Outcome {
        guard let profile, !comparisonReadFailed, !record.runReadFailed,
              currentCheckInAvailability != .unavailable else { return .absent(.readFailed) }
        if runs.isEmpty { return .absent(.noHistory) }
        if profile.usesCyclePhase { return .absent(.cyclePhase) }
        let confirmed = confirmedRuns(runs, profile: profile)
        if confirmed.isEmpty { return .absent(.contextNotRecorded) }
        guard let source = sleepSource(window) else { return .absent(.noSleepTimes) }

        let (observations, reasons) = await runningObservations(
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
            through: window.cutoff, split: window.split, calendar: window.calendar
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
                earlier: result.discovery.pairs, recent: result.heldOut.pairs,
                skipped: skipped(result, reasons: reasons)
            ))
        }
        return consistent([.init(measure: .runningSpeed, earlier: earlier, recent: latest)])
    }

    private func runningObservations(
        _ confirmed: [(RunActivity, RunEffortReport)], runs: [RunActivity], source: DataSourceKind,
        window: Span, weather: RunWeather
    ) async -> ([RunningRecoveryComparison.Observation], RunReasons) {
        let readings = sleepReadings(from: source)
        var observations: [RunningRecoveryComparison.Observation] = []
        var reasons = RunReasons()
        for (run, report) in confirmed {
            guard !Task.isCancelled else { break }
            let hour = run.kind == .treadmill ? nil : await weather(run)
            let day = CalendarDay(run.startedAt, calendar: window.calendar)
            let block = PlanSchedule.runningBlock(window.blocks, today: day, calendar: window.calendar)
            let ruledOut = painExclusion(run, window: window)
                ?? exclusion(run, on: day, among: runs, calendar: window.calendar)
            reasons.ruledOut[identity(run)] = ruledOut
            reasons.night[identity(run)] = nightReason(on: day, source: source)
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
        return (observations, reasons)
    }

    private func painExclusion(_ run: RunActivity, window: Span) -> RetrospectiveObservations.SkipReason? {
        if window.painReports.contains(where: { $0.reportsPain && $0.matches(run) }) { return .painReported }
        if let knownFrom = window.painKnownFrom, run.startedAt < knownFrom { return .painUnknown }
        return nil
    }

    private func identity(_ run: RunActivity) -> String { "\(run.source.rawValue):\(run.id)" }

    private func skipped(
        _ result: RunningRecoveryComparison.Evaluation, reasons: RunReasons
    ) -> [RetrospectiveObservations.SkipReason: Int] {
        var counts: [RetrospectiveObservations.SkipReason: Int] = [:]
        for part in [result.discovery, result.heldOut] {
            for (id, exclusion) in part.excludedRuns {
                let reason = skipReason(exclusion, ruledOut: reasons.ruledOut[id], night: reasons.night[id])
                if let reason { counts[reason, default: 0] += 1 }
            }
            if let unmatched = part.exclusions[.unmatched] { counts[.unmatched, default: 0] += unmatched }
        }
        return counts
    }

    private func skipReason(
        _ exclusion: RunningRecoveryComparison.Exclusion, ruledOut: RetrospectiveObservations.SkipReason?,
        night: RetrospectiveObservations.SkipReason?
    ) -> RetrospectiveObservations.SkipReason? {
        switch exclusion {
        case .context: ruledOut
        case .weather: .noTemperature
        case .reading: night ?? .noSleepReading
        case .outsideContrast: .sleepBetween
        case .interrupted: .paused
        case .hot: .hot
        case .incomplete: .tooShort
        case .unconfirmed: .otherRunType
        case .unfamiliar: .unfamiliar
        // Unrated runs are filtered earlier; duplicates and unmatched runs are not rejections of a run.
        case .duplicate, .effort, .heartRate, .unmatched: nil
        }
    }

    private func sleepReadings(from source: DataSourceKind) -> [RunningRecoveryComparison.Reading] {
        comparisonMetrics.compactMap { day in
            guard day.sleepOrigin == source, let seconds = day.sleepSeconds, isPlausibleNight(seconds),
                  let end = day.sleepEnd else {
                return nil
            }
            return .init(
                signal: .sleepHours, value: seconds / 3_600, day: day.day, availableAt: end,
                source: source.rawValue
            )
        }
    }

    private func isPlausibleNight(_ seconds: Double) -> Bool {
        seconds > 0 && seconds / 3_600 <= WeeklySleep.Settings().maximumHours
    }

    /// What keeps the night before a run of `day` out of the series from `source`; nil when nothing does.
    private func nightReason(
        on day: CalendarDay, source: DataSourceKind
    ) -> RetrospectiveObservations.SkipReason? {
        guard let night = comparisonMetrics.first(where: { $0.day == day && $0.sleepEnd != nil }),
              let seconds = night.sleepSeconds else { return nil }
        if night.sleepOrigin != source { return .otherSleepSource }
        return isPlausibleNight(seconds) ? nil : .implausibleNight
    }

    /// Runs with a route name, a rating and both comparability answers, as the copy the answer was saved for.
    private func confirmedRuns(
        _ runs: [RunActivity], profile: AthleteProfile
    ) -> [(RunActivity, RunEffortReport)] {
        profile.runEffortReports.compactMap { report in
            guard report.easyRunProtocol != nil, report.validRPE != nil, report.conditionsComparable == true,
                  report.progressionComparable == true, report.matchingIndex(in: runs) != nil
            else { return nil }
            let original = runOriginals.first { $0.source == report.source && $0.id == report.activityID }
            return original.map { ($0.applying(profile.timeTrialRuns ?? []), report) }
        }
    }

    /// Why a run cannot take part: it needs a check-in that day without illness, pain, warning signs, a named
    /// deviation cause, high stress or a "yes" to another check-in question, and no earlier training that day.
    /// Nil when it can. A poor night as the cause does not rule a run out: short sleep is what is being compared.
    private func exclusion(
        _ run: RunActivity, on day: CalendarDay, among runs: [RunActivity], calendar: Calendar
    ) -> RetrospectiveObservations.SkipReason? {
        guard let checkIn = comparisonCheckIns.last(where: { $0.day == day }) else { return .noCheckIn }
        guard !checkIn.isSick, checkIn.exerciseWarningSigns != true, checkIn.localizedPain == nil,
              checkIn.legResponse != .limited,
              checkIn.deviationCause == .poorNight || checkIn.deviationCause?.isExplanation != true,
              checkIn.reportsLifeStress != true,
              checkIn.context?.answer != .yes || checkIn.context?.question == .stress
        else { return .checkInRuledOut }
        func earlierToday(_ start: Date) -> Bool {
            start < run.startedAt && CalendarDay(start, calendar: calendar) == day
        }
        // A second copy of this run starts within a few minutes; only clearly separate runs compete.
        let trained = record.sessions.contains { earlierToday($0.startedAt) }
            || record.recordings.contains { earlierToday($0.startedAt) }
            || runs.contains { earlierToday($0.startedAt) && run.startedAt.timeIntervalSince($0.startedAt) > 600 }
            || record.cardio.contains { earlierToday($0.startedAt) }
        return trained ? .trainedEarlier : nil
    }

    // MARK: Recovery

    private func recoveryOutcome(
        _ days: [PersonalRecoveryResponse.Day], runs: [RunActivity], window: Span
    ) -> RetrospectiveObservations.Outcome {
        if comparisonReadFailed || record.runReadFailed { return .absent(.readFailed) }
        if runs.isEmpty, !hasStrength(in: window), !record.cardio.contains(where: { window.contains($0.startedAt) }) {
            return .absent(.noHistory)
        }
        if days.isEmpty { return .absent(.contextNotRecorded) }
        // Prespecified: overnight RMSSD, first night after training.
        let result = PersonalRecoveryResponse.compare(
            days: days, before: window.end.adding(days: 1, calendar: window.calendar), split: window.split, lag: 1,
            metric: .overnightRMSSD,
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

    /// Sessions logged here, and strength workouts recorded elsewhere.
    private func hasStrength(in window: Span) -> Bool {
        record.sessions.contains { window.contains($0.startedAt) }
            || record.recordings.contains { window.contains($0.startedAt) }
    }

    /// A difference is shown only when it does not read as zero and most matched pairs fall on the same side of zero
    /// in both periods.
    private func consistent(
        _ findings: [RetrospectiveObservations.Finding]
    ) -> RetrospectiveObservations.Outcome {
        let clear = findings.filter { finding in
            let smallest = finding.measure.smallestShownMedian
            guard abs(finding.earlier.median) > smallest, abs(finding.recent.median) > smallest else { return false }
            let earlier = direction(finding.earlier)
            return earlier != 0 && earlier == direction(finding.recent)
        }
        return clear.isEmpty ? .absent(.inconsistent) : .observed(clear)
    }

    private func direction(_ period: RetrospectiveObservations.Period) -> Int {
        RetrospectiveObservations.direction(of: period.directions, pairs: period.pairs)
    }

    /// The source of the latest timed night. Another source is a separate series and is not pooled.
    private func sleepSource(_ window: Span) -> DataSourceKind? {
        comparisonMetrics
            .filter { window.start <= $0.day && $0.day <= window.end && $0.sleepSeconds != nil && $0.sleepEnd != nil }
            .max { $0.day < $1.day }?.sleepOrigin
    }
}
