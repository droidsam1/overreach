import Analytics
import Domain
import Foundation
import PresentationKit

/// One reason behind the readiness light, with the strength of its evidence.
public struct ReadinessLine: Hashable, Sendable {
    public let text: String
    public let kind: ReadinessObservation.Kind
    public let evidence: String
    public let source: URL?
    /// "Learn more" for this reason (ADR-0030); often empty.
    public let readings: [Reading]
}

extension TodayModel {
    public var readinessLevel: ReadinessLevel { showsTrainingGuidance ? readiness.level : .red }
    public var readinessTitle: String {
        if let cycleReferralTitle { return cycleReferralTitle }
        return showsTrainingGuidance ? readiness.level.displayName : FuellingGuidance.clinicianMessage
    }

    /// Reported symptoms govern training suggestions independently of the readiness colour.
    public var symptomAdvice: String? {
        if let painGuidance, painGuidance.needsEmergencyCare { return painGuidance.title }
        if readiness.reasons.contains(.exerciseWarningSigns) {
            return L10n.text("Skip training and seek medical advice before returning to exercise.")
        }
        if let cycleReferralTitle { return cycleReferralTitle }
        if fuellingGuidance?.needsClinician == true { return FuellingGuidance.clinicianMessage }
        if let painGuidance, painGuidance.needsCareToday { return painGuidance.title }
        if readiness.reasons.contains(.runningPainLimitsTraining) {
            return L10n.text("Skip today's session and reassess the pain before running again.")
        }
        if readiness.reasons.contains(.markedSick) {
            return L10n.text("Rest today. Ease back into training once you feel well again.")
        }
        if readiness.reasons.contains(.symptomsLimitTraining) {
            return L10n.text("Skip training today and reassess how you feel.")
        }
        if let painGuidance, painGuidance.emphasis != .calm { return painGuidance.title }
        if checkIn?.legResponse == .limited {
            return L10n.text("Leave the leg session pending today.")
        }
        return nil
    }

    /// The warning check-in groups different symptoms. The emergency instruction is conditional.
    public var symptomUrgencyDetail: String? {
        guard readiness.reasons.contains(.exerciseWarningSigns) else { return nil }
        return L10n.text(
            "If chest discomfort is persistent or you are having severe trouble breathing, "
                + "seek emergency help now."
        )
    }

    public var symptomAdviceNotice: String? {
        symptomAdvice == nil ? nil : HealthAdviceText.disclaimer
    }

    /// Why the light has its colour, each reason with its evidence level.
    public var readinessLines: [ReadinessLine] {
        readiness.reasons.map { reason in
            let evidence = ReadinessRules.evidence(for: reason)
            let source = ReadinessRules.evidenceURL(for: reason)
            return ReadinessLine(
                text: text(for: reason), kind: observationKind(for: reason),
                evidence: evidence.level.displayName, source: source,
                // The research source already has its own link.
                readings: FurtherReading.readings(for: evidence).filter { $0.url != source }
            )
        }
    }

    public var hrvCoverageNote: String? {
        guard let coverage = readiness.hrvCoverage else { return hrvSkippedNote }
        guard !coverage.canCompare else { return nil }
        let series = coverage.metric?.seriesLabel ?? L10n.text("HRV")
        if coverage.baselineReadings < coverage.minimumBaselineReadings {
            return L10n.format(
                "Still building your usual HRV range ({1}: {2} of {3} comparable readings needed).",
                series, String(coverage.baselineReadings), String(coverage.minimumBaselineReadings)
            )
        }
        return L10n.format(
            "Too few comparable HRV readings ({1}) in the last {2} days ({3} available, {4} needed).",
            series, String(coverage.recentDays), String(coverage.recentReadings), String(coverage.minimumRecentReadings)
        )
    }

    /// Why no HRV series was judged when none had a usable reading in the recent window (ADR-0032).
    private var hrvSkippedNote: String? {
        guard let input = readiness.hrvInput, case .hrv(let series?) = input.input else { return nil }
        switch input.status {
        case .stale:
            guard let latest = input.latestDay else { return nil }
            let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            return L10n.format(
                "HRV not used today: no recent reading ({1}). The latest was on {2}.",
                series.metric.seriesLabel, latest.startDate(in: calendar).formatted(style.day().month(.abbreviated))
            )
        case .outOfRange:
            return L10n.format(
                "HRV not used today: the recent readings ({1}) are outside the plausible range.",
                series.metric.seriesLabel
            )
        default:
            return nil
        }
    }

    public var showsReadinessDetails: Bool { !readiness.reasons.isEmpty || !readiness.inputs.isEmpty }
    public var showsReadinessCard: Bool { loadedDay != nil }

    public var readinessSummary: String? {
        let supporting = readiness.reasons.filter { observationKind(for: $0) == .supporting }
        guard let first = supporting.first else { return hrvCoverageNote }
        if first == .markedSick { return L10n.text("You marked yourself as sick in today's check-in.") }
        // When a second signal escalates the light, show it alongside the first one.
        if readiness.level == .red, !first.advisesSkippingTraining, supporting.count > 1 {
            return text(for: first) + " " + text(for: supporting[1])
        }
        return text(for: first)
    }

    public var readinessObservations: [ReadinessObservation] { explanation.observations }
    public var readinessSources: [ReadinessSourceDetail] { explanation.sources }

    private func observationKind(for reason: ReadinessReason) -> ReadinessObservation.Kind {
        if reason == .missingData { return .unavailable }
        if reason.isContext { return .context }
        if case .hrvBelowBaseline = reason, readiness.reasons.contains(.hrvMayReflectCycle) {
            return .context
        }
        return .supporting
    }
    public var readinessRaceComparison: String? { isLoading ? nil : explanation.raceComparison }

    public var readinessTrainingContext: ReadinessTrainingContext? { isLoading ? nil : explanation.trainingContext }

    private var explanation: ReadinessExplanation {
        ReadinessExplanation(
            readiness: readiness, nights: recentNights, plausibleHRV: readinessSettings.plausibleHRVMs,
            training: recentTrainingDays, calendar: calendar, format: format
        )
    }

    /// Recent workouts feed the readiness explanation, the deload and the strength option; History lists them.
    public var trainingReadNote: String? {
        if assessmentFailed { return L10n.text("Calculation error") }
        if cycleToday.logReadFailed { return L10n.text("Could not load your cycle log.") }
        return trainingReadFailed ? L10n.text("Some recent workouts could not be loaded.") : nil
    }

    /// The signal tiles of the hero: at most three, chosen by `TodaySignal.signals`. Empty until a load finishes.
    public var signals: [TodaySignal] {
        guard showsTrainingGuidance else { return [] }
        return TodaySignal.signals(
            .init(
                today: loadedDay, metrics: metrics, nights: recentNights, readiness: readiness,
                load: deloadAdvice?.loadSignal, calendar: calendar, format: format
            )
        )
    }

    /// The level-2 Why screen. `readinessLines` stays available for VoiceOver and the Assistant context.
    public var why: TodayWhy {
        TodayWhy.make(
            .init(
                signals: .init(
                    today: loadedDay, metrics: metrics, nights: recentNights, readiness: readiness,
                    load: deloadAdvice?.loadSignal, calendar: calendar, format: format
                ),
                lines: readinessLines, trainingContext: readinessTrainingContext, sources: readinessSources,
                coverageNote: hrvCoverageNote, raceComparison: readinessRaceComparison
            )
        )
    }

    public var hrvMs: Double? { metrics?.hrvNightlyAverageMs }
    public var restingHeartRate: Double? { metrics?.restingHeartRate }
    /// Sleep in hours (stored in seconds).
    public var sleepHours: Double? { metrics?.sleepSeconds.map { $0 / 3_600 } }
    public var bodyBattery: Double? { metrics?.bodyBatteryHigh }
    public var steps: Double? { metrics?.steps.map(Double.init) }
    public var vo2Max: Double? { metrics?.vo2Max }
    public var stress: Double? { metrics?.averageStress }

    // A tile shows only when some connected source measures that metric: a value today or in the last 7 days. Without
    // an Apple Watch or Garmin there is no HRV tile at all, rather than an empty one.
    public var showsSleep: Bool { has(\.sleepSeconds) }
    public var showsHRV: Bool { has(\.hrvNightlyAverageMs) }
    public var showsRestingHeartRate: Bool { has(\.restingHeartRate) }
    public var showsSteps: Bool { has { $0.steps.map(Double.init) } }
    /// Body Battery and stress are Garmin's.
    public var showsBodyBattery: Bool { has(\.bodyBatteryHigh) }
    public var showsStress: Bool { has(\.averageStress) }
    public var showsVO2Max: Bool { has(\.vo2Max) }
    /// Whether any metric tile shows.
    public var showsMetrics: Bool {
        showsSleep || showsHRV || showsRestingHeartRate || showsSteps || showsBodyBattery || showsStress
            || showsVO2Max
    }

    /// The "Connect Garmin" card: for someone who said they use a Garmin and has not connected it, or when no source
    /// has given anything yet. Settings → Garmin is always there too.
    public var showsConnectGarmin: Bool {
        garmin != nil && !isGarminConnected && !isLoading && (wearsGarmin || !showsMetrics)
    }

    /// "Deep 1.2 h · REM 1.6 h (watch estimate)": consumer sleep staging agrees only fairly to moderately with a
    /// sleep lab (`wearable-sleep-stages`).
    public var sleepCaption: String? {
        guard let metrics, metrics.deepSleepSeconds != nil || metrics.remSleepSeconds != nil else { return nil }
        let hours = { (seconds: Double?) in self.format.number((seconds ?? 0) / 3_600, maxFractionDigits: 1) }
        return L10n.format(
            "Deep {1} h · REM {2} h (watch estimate)", hours(metrics.deepSleepSeconds), hours(metrics.remSleepSeconds)
        )
    }

    /// "RMSSD · 7-day avg 42 ms": the statistic shown for the latest night, and its weekly average. RMSSD and SDNN are
    /// separate series and never averaged together (ADR-0025).
    public var hrvCaption: String? {
        let latest = ([metrics].compactMap { $0 } + week.reversed()).lazy.compactMap(\.hrvMetric).first
        guard let latest else { return nil }
        let statistic = latest.rawValue.uppercased()
        guard let weekly = average({ $0.hrv(latest) }) else { return statistic }
        return statistic + " · " + self.weekly(format.number(weekly, maxFractionDigits: 0) + " ms")
    }

    /// Body Battery and stress are Garmin's own scores, not validated independently (`composite-scores`).
    public var bodyBatteryCaption: String { L10n.text("Garmin's estimate") }
    public var stressCaption: String { L10n.text("Garmin's estimate") }
    /// Watch VO2max estimates have a wide individual error: useful as a long-term trend (`wearable-vo2max`).
    public var vo2MaxCaption: String { L10n.text("Watch estimate, follow the trend") }
    public var restingHeartRateCaption: String? {
        average(\.restingHeartRate).map { weekly(format.number($0, maxFractionDigits: 0) + " bpm") }
    }
    public var sleepAverageCaption: String? {
        average(\.sleepSeconds).map { weekly(format.number($0 / 3_600, maxFractionDigits: 1) + " h") }
    }
    /// "Usually 8,400 a day" once there are enough days for the usual day (`walking-load-baseline`), otherwise the
    /// weekly average.
    public var stepsCaption: String? {
        if let usualSteps {
            return L10n.format("Usually {1} a day", format.number(usualSteps, maxFractionDigits: 0))
        }
        return average { $0.steps.map(Double.init) }.map { weekly(format.number($0, maxFractionDigits: 0)) }
    }

    /// "From Apple Health · Garmin" — where today's numbers come from.
    public var sourcesText: String? {
        guard let metrics, !metrics.sources.isEmpty else { return nil }
        let names = DataSourceKind.allCases.filter(metrics.sources.contains).map(\.displayName)
        return L10n.format("From {1}", names.joined(separator: " · "))
    }

    private var sourceWarningSignature: String? {
        guard !failedSources.isEmpty else { return nil }
        return failedSources.map { kind in "\(kind.rawValue):\(failureReasons[kind] ?? "")" }.joined(separator: "\n")
    }
    public var showsSourceWarning: Bool {
        guard let sourceWarningSignature else { return false }
        return dismissedSourceWarningSignature != sourceWarningSignature
    }
    public var sourceWarningMessage: String {
        let missingEntitlement =
            sourceWarningDetail?.localizedCaseInsensitiveContains("com.apple.developer.healthkit") == true
        if failedSources.contains(.appleHealth), missingEntitlement {
            return L10n.text("Apple Health is not connected on this install. Open Settings to connect it.")
        }
        let names = failedSources.map(\.displayName).joined(separator: ", ")
        return L10n.format("{1} could not be updated. Open Settings to check its connection.", names)
    }
    public func dismissSourceWarning() {
        guard let sourceWarningSignature else { return }
        dismissedSourceWarningSignature = sourceWarningSignature
        saveDismissedSourceWarningSignature(sourceWarningSignature)
    }
    /// "Apple Health: <system message>" for each failed source, one per line.
    public var sourceWarningDetail: String? {
        let lines = failedSources.compactMap { kind in failureReasons[kind].map { "\(kind.displayName): \($0)" } }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    public var showsNoDataHint: Bool { !isLoading && metrics == nil && failedSources.isEmpty }
    /// The "Connect Apple Health" button: shown while there is nothing to display.
    public var showsConnectHealth: Bool { !isLoading && metrics == nil }

    func text(for reason: ReadinessReason) -> String {
        ReadinessReasonText.text(for: reason, readiness: readiness, format: format)
    }

    func has(_ value: (DailyMetrics) -> Double?) -> Bool {
        metrics.flatMap(value) != nil || week.contains { value($0) != nil }
    }

    private func average(_ value: (DailyMetrics) -> Double?) -> Double? {
        let values = week.compactMap(value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func weekly(_ value: String) -> String {
        L10n.format("7-day avg {1}", value)
    }
}
