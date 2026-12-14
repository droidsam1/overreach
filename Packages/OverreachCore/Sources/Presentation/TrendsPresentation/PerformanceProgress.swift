import Analytics
import Domain
import Foundation
import PresentationKit

private let estimatedOneRepMaxExclusions = L10n.text(
    "Estimated 1RM excludes warm-ups, drop sets, incomplete work, and excluded exercises."
)

public enum PerformanceDistance: Int, CaseIterable, Identifiable, Sendable {
    case oneKilometer = 1, fiveKilometers = 5, tenKilometers = 10

    public var id: Int { rawValue }
    public var title: String { L10n.format("{1} km", String(rawValue)) }

    var distance: RunningPerformance.Distance {
        switch self {
        case .oneKilometer: .oneKilometer
        case .fiveKilometers: .fiveKilometers
        case .tenKilometers: .tenKilometers
        }
    }
}

public enum PerformanceSession: Hashable, Sendable {
    case run(RunActivity)
    case strength(sessionID: UUID, setID: UUID)

    /// Strength points open the session report directly; run points keep their existing detail route.
    public var reportSessionID: UUID? {
        guard case let .strength(sessionID, _) = self else { return nil }
        return sessionID
    }
}

public struct PerformancePoint: Identifiable, Sendable {
    public let id: PerformanceSession
    public let date: Date
    public let value: Double
    public let valueText: String
    public let detail: String
    let source: DataSourceKind?

    public var sourceName: String? { source?.displayName }

    init(
        id: PerformanceSession, date: Date, value: Double, valueText: String, detail: String,
        source: DataSourceKind? = nil
    ) {
        self.id = id
        self.date = date
        self.value = value
        self.valueText = valueText
        self.detail = detail
        self.source = source
    }
}

public struct PerformanceSeries: Identifiable, Sendable {
    public enum Unit: Equatable, Sendable {
        case elapsedSeconds, weight, reps, heartRate
    }

    public enum ResultKind: Equatable, Sendable {
        case recorded, estimated, upperBound

        public var title: String {
            switch self {
            case .recorded: L10n.text("Recorded")
            case .estimated: L10n.text("Estimated")
            case .upperBound: L10n.text("Time upper bound")
            }
        }
    }

    public let id: String
    public let title: String
    public let unit: Unit
    public let resultKind: ResultKind
    public let points: [PerformancePoint]
    public let best: PerformancePoint?
    public internal(set) var comparison: String
    public let hasComparableChange: Bool
    public var trend: String?
    /// Full, accessible explanation of the comparison and its limits.
    public var trendAccessibilitySummary: String?
    public var context: String?
    let sources: Set<DataSourceKind>

    public var hasMultipleSources: Bool { sources.count > 1 }
    let format: Format

    public func axisLabel(_ value: Double) -> String {
        switch unit {
        case .weight: format.weight(value)
        case .reps, .heartRate: format.number(value)
        case .elapsedSeconds: format.minutesAndSeconds(Int(value.rounded()))
        }
    }
}

/// One exercise with recorded sets in the selected period.
public struct StrengthPerformanceOption: Identifiable, Sendable {
    public let id: String
    public let title: String
    let exercise: Exercise
    let sets: [StrengthPerformance.RecordedSet]
    let history: [ExerciseExposure]
    let settings: ProgressionSettings
    let target: ExerciseTarget
    let status: ExerciseStatus
}

private struct RankedLift {
    let option: StrengthPerformanceOption
    let count: Int
    let last: Date
}

struct PerformanceProgress {
    let window: PerformanceComparison
    let format: Format

    func running(_ results: [RunningPerformance.BestTime]) -> [PerformanceSeries] {
        RunActivity.Kind.allCases.flatMap { kind in
            let matching = results.filter { $0.kind == kind }
            let exact = matching.filter { $0.coverage != .nearWholeActivity }.map(runPoint)
            let nearby = matching.filter { $0.coverage == .nearWholeActivity }.map(runPoint)
            let title = runTitle(kind)
            let measured = makeSeries(kind.rawValue, title: title, unit: .elapsedSeconds, points: exact)
            guard !nearby.isEmpty else { return [measured] }
            let bound = makeSeries(
                "\(kind.rawValue)-bound", title: L10n.format("{1} · Time upper bounds", title),
                unit: .elapsedSeconds, points: nearby, resultKind: .upperBound
            )
            return [measured, bound]
        }
    }

    private func runPoint(_ result: RunningPerformance.BestTime) -> PerformancePoint {
        let isBound = result.coverage == .nearWholeActivity
        let seconds = isBound ? result.elapsedSeconds.rounded(.up) : result.elapsedSeconds
        let clock = text(seconds, unit: .elapsedSeconds)
        let source = result.run.source.displayName
        let observedMeters = format.number(result.observedDistanceMeters, maxFractionDigits: 2)
        return PerformancePoint(
            id: .run(result.run), date: result.run.startedAt, value: result.elapsedSeconds,
            valueText: isBound ? L10n.format("≤ {1}", clock) : clock,
            detail: isBound ? L10n.format("{1} · Observed at {2} m", source, observedMeters)
                : result.coverage == .trackSamples ? L10n.format("{1} · From the recorded track", source) : source
        )
    }

    func heartRate(
        _ segments: [ComparableRunningHeartRate.Segment], now: Date, calendar: Calendar
    ) -> PerformanceSeries? {
        guard let comparison = ComparableRunningHeartRate.compare(segments: segments, window: window) else {
            return nil
        }
        let pace = comparison.paceSecondsPerKilometer
        let band = L10n.format(
            "{1}–{2} /km", text(pace.lowerBound, unit: .elapsedSeconds), text(pace.upperBound, unit: .elapsedSeconds)
        )
        let points = comparison.segments.map { segment in
            PerformancePoint(
                id: .run(segment.run), date: segment.run.startedAt, value: segment.heartRateBPM,
                valueText: text(segment.heartRateBPM, unit: .heartRate), detail: segment.run.source.displayName
            )
        }
        let observations = comparison.segments.map { segment in
            PerformanceTrend.Observation(
                sessionID: "\(segment.run.source.rawValue):\(segment.run.id)", date: segment.run.startedAt,
                value: segment.heartRateBPM, comparisonKey: band
            )
        }
        let label = PerformanceTrend.runningHeartRate(
            observations, through: now, windowDays: window.days, calendar: calendar
        )
        var series = makeSeries("heart-rate", title: band, unit: .heartRate, points: points)
        series.trend = trendText(label)
        if let cadence = comparison.cadenceStepsPerMinute {
            series.context = L10n.format("Median cadence {1} steps/min", format.number(cadence))
        }
        return series
    }

    private func runTitle(_ kind: RunActivity.Kind) -> String {
        switch kind {
        case .race: L10n.text("Recorded race")
        case .training: L10n.text("Outdoor training")
        case .treadmill: L10n.text("Treadmill")
        case .unknown: L10n.text("Run type unknown")
        }
    }

    /// One option per exercise, the most trained in the period first.
    func strengthOptions(
        _ sets: [StrengthPerformance.RecordedSet], exercises: [Exercise], sessions: [StrengthSession],
        storedSettings: [UUID: ProgressionSettings], routines: [Routine], now: Date,
        weightUnit: WeightUnit = .kilograms
    ) -> [StrengthPerformanceOption] {
        let names = Exercise.displayNames(exercises)
        let byExercise = Dictionary(grouping: sets, by: \.exerciseID)
        let options = exercises.compactMap { exercise -> RankedLift? in
            guard let exerciseSets = byExercise[exercise.id] else { return nil }
            let visible = exerciseSets.filter { window.includes($0.date) }
            guard !visible.isEmpty else { return nil }
            let sessionCount = { (recorded: [StrengthPerformance.RecordedSet]) in
                Set(recorded.map(\.sessionID)).count
            }
            let history = ExerciseExposure.history(of: exercise.id, in: sessions)
            let settings = resolvedSettings(
                exercise: exercise, sessions: sessions, stored: storedSettings[exercise.id],
                routines: routines, weightUnit: weightUnit
            )
            let last = sessions.filter { $0.entries.contains(where: { $0.exerciseID == exercise.id }) }
                .max { $0.startedAt < $1.startedAt }
            let routine = last?.routineID.flatMap { id in routines.first { $0.id == id } }
            let resolved = RoutineExerciseTargets.resolve(
                exercise, sessions: sessions, stored: storedSettings[exercise.id],
                context: .init(routine: routine, focus: last?.focus, weightUnit: weightUnit)
            )
            let option = StrengthPerformanceOption(
                id: exercise.id.uuidString, title: names[exercise.id] ?? exercise.name,
                exercise: exercise, sets: exerciseSets,
                history: history, settings: resolved.settings, target: resolved.target,
                status: LiftStatus.assess(
                    exerciseID: exercise.id, history: history, settings: resolved.settings, now: now
                ).status
            )
            return RankedLift(
                option: option, count: sessionCount(visible), last: visible.map(\.date).max() ?? .distantPast
            )
        }
        return options.sorted {
            ($0.count, $0.last) != ($1.count, $1.last)
                ? ($0.count, $0.last) > ($1.count, $1.last)
                : $0.option.title.localizedStandardCompare($1.option.title) == .orderedAscending
        }.map(\.option)
    }

    func strengthSeries(
        _ option: StrengthPerformanceOption, profile: AthleteProfile?, now: Date,
        calendar: Calendar
    ) -> [PerformanceSeries] {
        let exercise = option.exercise
        let sets = option.sets
        let groupedSets = Dictionary(grouping: sets, by: \.source)
        let setsBySource = DataSourceKind.allCases.compactMap { groupedSets[$0] }
        let visible = sets.filter { window.includes($0.date) }
        var series = [
            record(.heaviestLoad, id: "heaviest", title: L10n.text("Heaviest set"), in: setsBySource),
            record(.measuredOneRepMax, id: "max", title: L10n.text("Recorded max single"), in: setsBySource)
        ]
        let estimates = StrengthPerformance.estimatedOneRepMax(in: sets, exercise: exercise)
        var estimated = makeSeries(
            "estimated", title: L10n.text("Estimated 1RM"), unit: .weight,
            points: estimates.map { strengthPoint($0.set, value: $0.weightKg, unit: .weight) },
            resultKind: .estimated
        )
        let observations = estimates.map {
            PerformanceTrend.Observation(
                sessionID: $0.set.sessionID.uuidString, date: $0.set.date, value: $0.weightKg,
                comparisonKey: "\($0.set.exerciseID):\($0.set.source.rawValue):\($0.equationVersion)"
            )
        }
        let trend = PerformanceTrend.strength(
            observations, context: .init(through: now, profile: profile, calendar: calendar)
        )
        estimated.trend = trendText(trend)
        let comparable = estimates.filter { window.contains($0.set.date) }
        let dates = comparable.map { $0.set.date }
        let range: String
        if let first = dates.min(), let last = dates.max() {
            range = L10n.format(
                "Comparable sessions {1} · {2} to {3}", String(comparable.count),
                first.formatted(date: .abbreviated, time: .omitted), last.formatted(date: .abbreviated, time: .omitted)
            )
        } else {
            range = L10n.text("No comparable sessions in this period")
        }
        let targetLine = option.target.sets.compactMap { set -> String? in
            guard let weight = set.weightKg else { return nil }
            return L10n.format("{1} × {2}", format.weight(weight), String(set.reps))
        }.first
        let state: String
        switch option.status {
        case .notEnoughData: state = L10n.text("Progression status: insufficient comparable history")
        case .progressing: state = L10n.text("Progression status: progressing")
        case .holding: state = L10n.text("Progression status: holding")
        case let .stalled(_): state = L10n.text("Progression status: stall finding")
        }
        let estimateLimit = L10n.text("Estimated 1RM is a heuristic, not a measured max.")
        estimated.context = L10n.format("{1} · {2}", range, estimateLimit)
        let exclusions = L10n.text(estimatedOneRepMaxExclusions)
        let method = L10n.text("Trend method: heuristic comparison of comparable session medians.")
        let nextTarget = option.history.isEmpty ? nil : L10n.format(
            "Existing next-session target: {1}", targetLine ?? L10n.text("Repeat the current prescription")
        )
        estimated.trendAccessibilitySummary = [estimated.trend, range, exclusions, method, state, nextTarget]
            .compactMap { $0 }
            .joined(separator: " ")
        if case .stalled = option.status {
            estimated.trend = L10n.format("{1} · {2}", estimated.trend ?? "", L10n.text("Existing stall finding"))
        }
        if visible.contains(where: { $0.source == .app }), StrengthPerformance.equationVersion(for: exercise) != nil {
            series.append(estimated)
        }
        for reps in Set(visible.map(\.reps)).sorted() {
            series.append(record(
                .loadAtReps(reps), id: "reps-\(reps)", title: L10n.format("Heaviest at {1} reps", String(reps)),
                in: setsBySource
            ))
        }
        var shownLoads: Set<String> = []
        for load in Set(visible.map(\.weightKg)).sorted() where shownLoads.insert(format.weight(load)).inserted {
            series.append(record(
                .repsAtLoad(load), id: "weight-\(load)",
                title: L10n.format("Most reps at {1}", format.weight(load)), in: setsBySource, unit: .reps
            ))
        }
        return series.filter { !$0.points.isEmpty || $0.resultKind == .estimated }
    }

    private func resolvedSettings(
        exercise: Exercise, sessions: [StrengthSession], stored: ProgressionSettings?, routines: [Routine],
        weightUnit: WeightUnit
    ) -> ProgressionSettings {
        let last = sessions.filter { $0.entries.contains(where: { $0.exerciseID == exercise.id }) }
            .max { $0.startedAt < $1.startedAt }
        let routine = last?.routineID.flatMap { id in routines.first { $0.id == id } }
        return ProgressionTargets.settings(
            for: exercise, stored: stored, focus: stored?.focus ?? last?.focus ?? routine?.focus,
            prescription: routine?.prescription(for: exercise.id), weightUnit: weightUnit
        )
    }

    private func record(
        _ metric: StrengthPerformance.Record, id: String, title: String,
        in setsBySource: [[StrengthPerformance.RecordedSet]], unit: PerformanceSeries.Unit = .weight
    ) -> PerformanceSeries {
        let results = setsBySource.flatMap { StrengthPerformance.records(in: $0, matching: metric) }
        return makeSeries(id, title: title, unit: unit, points: results.map {
            strengthPoint($0, value: unit == .reps ? Double($0.reps) : $0.weightKg, unit: unit)
        })
    }

    private func strengthPoint(
        _ set: StrengthPerformance.RecordedSet, value: Double, unit: PerformanceSeries.Unit
    ) -> PerformancePoint {
        var detail = L10n.format("{1} reps at {2}", String(set.reps), format.weight(set.weightKg))
        if let rpe = set.rpe {
            detail = L10n.format("{1} · RPE {2}", detail, format.number(rpe))
        }
        return PerformancePoint(
            id: .strength(sessionID: set.sessionID, setID: set.setID), date: set.date, value: value,
            valueText: text(value, unit: unit), detail: detail, source: set.source
        )
    }

    func makeSeries(
        _ id: String, title: String, unit: PerformanceSeries.Unit, points: [PerformancePoint],
        resultKind: PerformanceSeries.ResultKind = .recorded, includesPrevious: Bool = false
    ) -> PerformanceSeries {
        let visible = points.filter { includesPrevious ? window.contains($0.date) : window.includes($0.date) }
            .sorted { ($0.date, $0.source?.rawValue ?? "") < ($1.date, $1.source?.rawValue ?? "") }
        let best = unit == .heartRate ? nil : visible.min { left, right in
            unit == .elapsedSeconds ? left.value < right.value : left.value > right.value
        }
        let summary = window.summarize(points, date: \.date, value: \.value)
        let counts = L10n.format(
            "Sessions this period {1} · Previous period {2}",
            String(summary.currentCount), String(summary.previousCount)
        )
        // Imported and local sets can use different load conventions.
        let comparisonSources = Set(points.lazy.filter { window.contains($0.date) }.compactMap(\.source))
        let comparableDelta = resultKind != .upperBound && comparisonSources.count <= 1 ? summary.delta : nil
        let comparison: String
        if let delta = comparableDelta {
            let direction = delta < 0 ? "−" : delta > 0 ? "+" : ""
            comparison = L10n.format("Median change {1} · {2}", direction + text(abs(delta), unit: unit), counts)
        } else {
            comparison = counts
        }
        let visibleSources = Set(visible.compactMap(\.source))
        return PerformanceSeries(
            id: id, title: title, unit: unit, resultKind: resultKind, points: visible, best: best,
            comparison: comparison, hasComparableChange: comparableDelta != nil, sources: visibleSources,
            format: format
        )
    }

    private func text(_ value: Double, unit: PerformanceSeries.Unit) -> String {
        switch unit {
        case .elapsedSeconds: format.minutesAndSeconds(Int(value.rounded()))
        case .weight: format.weight(value)
        case .reps: L10n.format("{1} reps", format.number(value))
        case .heartRate: format.number(value) + " bpm"
        }
    }

    func trendText(_ label: PerformanceTrend.Label) -> String {
        switch label {
        case .insufficientEvidence: L10n.text("Insufficient evidence for a trend")
        case .improving: L10n.text("Improving")
        case .stable: L10n.text("Stable across comparable sessions")
        case .withinVariability: L10n.text("Within normal variability")
        case .declining: L10n.text("Declining")
        case .possiblePlateau: L10n.text("Within normal variability")
        }
    }
}
