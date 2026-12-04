import Analytics
import Domain
import Foundation

// MARK: - Recovery, pain and missing data

extension AthleteAnalysisBuilder.Context {
    /// RMSSD and SDNN are different statistics on different scales.
    static let hrvMetricType = EvidenceReference(key: "hrv-metric-type", level: .moderate)

    /// Daily metrics in the covered days. When several sources report a day, one value is kept per day, from the
    /// richer source (Garmin, then Apple Health), as for runs.
    func recovery(_ days: [CalendarDay]) -> AthleteAnalysis.Recovery? {
        let wanted = Set(days)
        let rows = pack.dailyMetrics.filter { PlanImporter.day($0.date).map(wanted.contains) ?? false }
        let hrv = ["rmssd", "sdnn", "unknown"].compactMap { metric -> AthleteAnalysis.HRV? in
            let trend = trend(rows.filter { ($0.hrvMetric ?? "unknown") == metric }, days: days, value: \.hrvMs)
            return trend.map {
                .init(metric: metric, trend: $0, evidenceKey: Self.hrvMetricType.key)
            }
        }
        let recovery = AthleteAnalysis.Recovery(
            hrv: hrv,
            restingHeartRate: trend(rows, days: days, value: \.restingHeartRate),
            sleepSeconds: trend(rows, days: days, value: \.sleepSeconds, places: 0),
            steps: trend(rows, days: days, value: { $0.steps.map(Double.init) }, places: 0),
            sources: Array(Set(rows.flatMap { $0.source.split(separator: ",").map(String.init) })).sorted()
        )
        let empty = recovery.hrv.isEmpty && recovery.restingHeartRate == nil && recovery.sleepSeconds == nil
            && recovery.steps == nil
        return empty ? nil : recovery
    }

    private func trend(
        _ rows: [ContextPack.Metrics], days: [CalendarDay], value: (ContextPack.Metrics) -> Double?, places: Int = 1
    ) -> AthleteAnalysis.Trend? {
        let byDay = Dictionary(grouping: rows) { $0.date }
        let daily = days.map { day in
            byDay[day.description]?.sorted { rank($0.source) < rank($1.source) }.lazy.compactMap(value).first
        }
        let values = daily.compactMap { $0 }
        guard let mean = AthleteAnalysisBuilder.mean(values) else { return nil }
        let half = days.count / 2
        let round = { (value: Double?) in value.map { AthleteAnalysisBuilder.rounded($0, places: places) } }
        return .init(
            days: values.count, windowDays: days.count, mean: AthleteAnalysisBuilder.rounded(mean, places: places),
            earlierMean: round(AthleteAnalysisBuilder.mean(daily.prefix(half).compactMap { $0 })),
            laterMean: round(AthleteAnalysisBuilder.mean(daily.suffix(days.count - half).compactMap { $0 }))
        )
    }

    private func rank(_ sources: String) -> Int {
        if sources.contains(DataSourceKind.garmin.rawValue) { return 0 }
        return sources.contains(DataSourceKind.appleHealth.rawValue) ? 1 : 2
    }

    func pain(_ runs: [AthleteAnalysisRecords.Run], days: Set<CalendarDay>) -> AthleteAnalysis.Pain? {
        if let shared, !shared.contains(.personal) { return nil }
        let answers: [ContextPack.RunPain] = runs.compactMap(\.pain)
        let checkIns: [ContextPack.LocalizedPainInfo] = pack.checkIns
            .filter { PlanImporter.day($0.date).map(days.contains) ?? false }
            .compactMap(\.localizedPain)
        let during: Int? = answers.compactMap(\.severityDuring).max()
        let after: Int? = answers.compactMap(\.severityAfter).max()
        let unsettled: Int = answers.filter { $0.settledByMorning == false }.count
        let flagged: Int = checkIns.filter { $0.redFlags?.isEmpty == false }.count
        return AthleteAnalysis.Pain(
            runsWithAnswers: answers.count,
            runsWithoutAnswers: runs.count - answers.count,
            maximumSeverityDuring: during,
            maximumSeverityAfter: after,
            notSettledByMorning: unsettled,
            checkInsWithLocalizedPain: checkIns.count,
            checkInsWithRedFlags: flagged,
            evidenceKey: LocalizedPainEvidence.guidance.key
        )
    }

    func missing(_ window: AthleteAnalysis.Window) -> [AthleteAnalysis.Missing] {
        var missing: [AthleteAnalysis.Missing] = []
        let add = { (key: String, reason: String, count: Int?) in
            missing.append(.init(key: key, reason: reason, count: count))
        }
        let uncovered = window.coverage.uncoveredWeeks
        if uncovered > 0 { add("coverage", "notInContext", uncovered) }
        let withoutRPE = window.strength.workingSets - window.strength.workingSetsWithRPE
        if withoutRPE > 0 { add("rpe", "notRecorded", withoutRPE) }
        let withoutLoad = window.strength.sessions - window.strength.sessionLoadSessions
        if withoutLoad > 0 { add("sessionLoad", "notRecorded", withoutLoad) }
        let unmapped = window.exercises.filter { $0.unmapped == true }.count
        if unmapped > 0 { add("muscleMapping", "notRecorded", unmapped) }
        if window.running.runsWithoutContinuityData > 0 {
            add("runWalk", "notRecorded", window.running.runsWithoutContinuityData)
        }
        return missing + missingHealth(window)
    }

    private func missingHealth(_ window: AthleteAnalysis.Window) -> [AthleteAnalysis.Missing] {
        var missing: [AthleteAnalysis.Missing] = []
        let add = { (key: String, reason: String, count: Int?) in
            missing.append(.init(key: key, reason: reason, count: count))
        }
        let recovery = window.recovery
        if recovery?.hrv.isEmpty ?? true { add("hrv", reason(.heart), nil) }
        if recovery?.restingHeartRate == nil { add("restingHeartRate", reason(.heart), nil) }
        if recovery?.sleepSeconds == nil { add("sleep", reason(.sleep), nil) }
        if recovery?.steps == nil { add("steps", reason(.movement), nil) }
        if let pain = window.pain {
            if pain.runsWithoutAnswers > 0 { add("pain", reason(.personal), pain.runsWithoutAnswers) }
        } else {
            add("pain", reason(.personal), nil)
        }
        return missing
    }

    /// Why a group's data is absent: withheld, shared but not recorded, or unknown when the selection is not known.
    private func reason(_ group: ContextMetricGroup) -> String {
        guard let shared else { return "absent" }
        return shared.contains(group) ? "notRecorded" : "notShared"
    }
}
