import Domain
import Foundation

/// One contrast per complete cycle per outcome: the mean in the days before the next period minus the mean of the
/// other non-bleeding days (`cycle-personal-patterns`, `docs/design/cycle-implementation.md` S11 step 1). It states
/// no effect and changes no target. Pure functions.
///
/// `observations` gives the session values; `CycleAdjustment` (S11 step 2) goes between it and `contrasts`.
public enum CycleContrasts {
    public static let evidence = EvidenceReference(key: "cycle-personal-patterns", level: .heuristic)
    /// Heuristic: the primary window is this many days before the next period.
    public static let windowDays = 5
    /// Heuristic: sessions an exercise needs at one identical load before its sets are compared.
    public static let minimumSessionsPerLoad = 3
    /// Heuristic: runs shorter than this give no heart rate value.
    public static let minimumRunSeconds = 1_200.0
    /// Heuristic: a run counts when its pace is within this fraction of the median pace.
    public static let paceTolerance = 0.10

    public enum Outcome: String, CaseIterable, Sendable {
        case liftingRPE, reps, runHeartRate, restingHeartRate, symptomSeverity, sleep, hrv
    }

    /// The value of one session, run or day.
    public struct Observation: Hashable, Sendable {
        /// Session or run identifier; the date for a daily value.
        public let id: String
        public let startedAt: Date
        public let day: CalendarDay
        public var value: Double
        /// Seconds per kilometre, an extra covariate for runs; `nil` for lifting.
        public let pace: Double?

        public init(
            id: String, startedAt: Date, day: CalendarDay, value: Double, pace: Double? = nil
        ) {
            self.id = id
            self.startedAt = startedAt
            self.day = day
            self.value = value
            self.pace = pace
        }
    }

    public struct Contrast: Hashable, Sendable {
        public let cycleStart: CalendarDay
        /// The start of the next cycle.
        public let nextStart: CalendarDay
        /// Mean in the window minus mean outside it.
        public let value: Double
        public let insideCount: Int
        public let outsideCount: Int
    }

    /// Recorded training and the context that excludes a day, as in comparable observations. The cycle log is not
    /// one: cramps and headache exclude nothing (ADR-0079).
    public struct Record: Sendable {
        public var sessions: [StrengthSession]
        public var runs: [RunActivity]
        public var checkIns: [CheckIn]
        public var painReports: [RunPainReport]
        /// Deload periods; they exclude reps only.
        public var deloads: [ClosedRange<CalendarDay>]
        /// Competition days besides those of runs recorded as races.
        public var competitionDays: Set<CalendarDay>
        /// Recovery values; a day's sleep is the night that ended on it.
        public var metrics: [DailyMetrics]
        /// The cycle log, read for symptom severity only.
        public var logs: [CycleDayLog]

        public init(
            sessions: [StrengthSession] = [], runs: [RunActivity] = [], checkIns: [CheckIn] = [],
            painReports: [RunPainReport] = [], deloads: [ClosedRange<CalendarDay>] = [],
            competitionDays: Set<CalendarDay> = [], metrics: [DailyMetrics] = [], logs: [CycleDayLog] = []
        ) {
            self.sessions = sessions
            self.runs = runs
            self.checkIns = checkIns
            self.painReports = painReports
            self.deloads = deloads
            self.competitionDays = competitionDays
            self.metrics = metrics
            self.logs = logs
        }
    }

    /// Session and day values of each outcome on the days nothing excludes, oldest first.
    public static func observations(
        _ record: Record, calendar: Calendar = .current
    ) -> [Outcome: [Observation]] {
        let runs = RunDeduplication.removingDuplicates(record.runs)
        let excluded = excludedDays(record, runs: runs, calendar: calendar)
        let sessions = record.sessions.filter {
            $0.endedAt != nil && !excluded.contains(CalendarDay($0.startedAt, calendar: calendar))
        }
        let loaded = sessions.filter { session in
            let day = CalendarDay(session.startedAt, calendar: calendar)
            return !record.deloads.contains { $0.contains(day) }
        }
        return [
            .liftingRPE: lifting(sessions, calendar: calendar) { set in
                set.rpe.flatMap { (1...10).contains($0) ? $0 : nil }
            },
            .reps: lifting(loaded, calendar: calendar) { set in set.reps.map(Double.init) },
            .runHeartRate: runHeartRate(asRecorded(runs, in: record.runs), excluding: excluded, calendar: calendar)
        ].merging(dailyObservations(record, excluding: excluded, calendar: calendar)) { session, _ in session }
    }

    /// Contrasts of one outcome, oldest first. Only complete cycles without a probably missed log at any age, in a
    /// natural cycle that is not paused, with at least one observation on each side. Bleeding days are on neither
    /// side.
    public static func contrasts(
        of observations: [Observation], history: CycleHistory, mode: CycleTrackingMode,
        pregnancyOrBreastfeeding: Bool = false, calendar: Calendar = .current
    ) -> [Contrast] {
        sides(
            of: observations, history: history, mode: mode,
            pregnancyOrBreastfeeding: pregnancyOrBreastfeeding, calendar: calendar
        ).compactMap { sides in
            guard sides.hasBoth else { return nil }
            return Contrast(
                cycleStart: sides.cycle.start, nextStart: sides.cycle.end,
                value: mean(sides.inside.map(\.value)) - mean(sides.outside.map(\.value)),
                insideCount: sides.inside.count, outsideCount: sides.outside.count
            )
        }
    }

    /// The observations of one usable complete cycle, split by the window. Bleeding days are on neither side.
    struct Sides {
        let cycle: CycleHistory.Length
        var inside: [Observation] = []
        var outside: [Observation] = []

        var hasBoth: Bool { !inside.isEmpty && !outside.isEmpty }
    }

    /// Every usable complete cycle, oldest first; none outside a natural cycle or when paused.
    static func sides(
        of observations: [Observation], history: CycleHistory, mode: CycleTrackingMode,
        pregnancyOrBreastfeeding: Bool, calendar: Calendar
    ) -> [Sides] {
        guard mode == .naturalCycle, !pregnancyOrBreastfeeding else { return [] }
        let bleeding = Set(history.events.map(\.day))
        let counted = observations.filter { !bleeding.contains($0.day) }
        return history.patternLengths.filter(\.isUsable).map { cycle in
            let windowStart = cycle.end.adding(days: -windowDays, calendar: calendar)
            var sides = Sides(cycle: cycle)
            for observation in counted where observation.day >= cycle.start && observation.day < cycle.end {
                if observation.day >= windowStart {
                    sides.inside.append(observation)
                } else {
                    sides.outside.append(observation)
                }
            }
            return sides
        }
    }

    /// Each kept run as its own source recorded it, without values filled from the dropped copy: heart rate and
    /// distance from different devices are never pooled.
    private static func asRecorded(_ kept: [RunActivity], in all: [RunActivity]) -> [RunActivity] {
        let identity = RunningRecoveryComparison.identity
        let own = Dictionary(all.map { (identity($0), $0) }, uniquingKeysWith: { first, _ in first })
        return kept.compactMap { own[identity($0)] }
    }

    /// Sick days, warning signs, reported pain, travel, unusual stress and competition days.
    private static func excludedDays(
        _ record: Record, runs: [RunActivity], calendar: Calendar
    ) -> Set<CalendarDay> {
        var days = record.competitionDays
        days.formUnion(record.checkIns.filter(isConfounded).map(\.day))
        days.formUnion(record.painReports.filter(\.reportsPain).map {
            CalendarDay($0.startedAt, calendar: calendar)
        })
        days.formUnion(runs.filter { $0.kind == .race }.map { CalendarDay($0.startedAt, calendar: calendar) })
        return days
    }

    private static func isConfounded(_ checkIn: CheckIn) -> Bool {
        let confirmedSymptom = checkIn.context.map {
            $0.answer == .yes && ($0.question == .symptoms || $0.question == .runningPain)
        } ?? false
        return checkIn.isSick || checkIn.exerciseWarningSigns == true || checkIn.localizedPain != nil
            || checkIn.deviationCause == .travel || checkIn.reportsLifeStress == true || confirmedSymptom
    }

    private struct LoadKey: Hashable {
        let exercise: UUID
        /// Grams, so that identical loads group together.
        let grams: Int
    }

    /// Per exercise and load, each session's mean minus the mean of those session means; a session's value is the
    /// mean over its loads.
    private static func lifting(
        _ sessions: [StrengthSession], calendar: Calendar, value: (WorkoutSet) -> Double?
    ) -> [Observation] {
        var groups: [LoadKey: [UUID: Double]] = [:]
        for session in sessions {
            var values: [LoadKey: [Double]] = [:]
            for exercise in Set(session.entries.map(\.exerciseID)) {
                guard let exposure = ExerciseExposure.history(of: exercise, in: [session]).first,
                      !exposure.usesDifferentEquipment else { continue }
                for set in exposure.sets {
                    guard let result = value(set) else { continue }
                    let grams = Int(((set.weightKg ?? 0) * 1_000).rounded())
                    values[LoadKey(exercise: exercise, grams: grams), default: []].append(result)
                }
            }
            for (key, found) in values { groups[key, default: [:]][session.id] = mean(found) }
        }
        var deviations: [UUID: [Double]] = [:]
        for group in groups.values where group.count >= minimumSessionsPerLoad {
            // Sorted so that the floating-point sums do not depend on dictionary order.
            let usual = mean(group.values.sorted())
            for (session, result) in group { deviations[session, default: []].append(result - usual) }
        }
        return sessions.sorted { $0.startedAt < $1.startedAt }.compactMap { session in
            deviations[session.id].map {
                Observation(
                    id: session.id.uuidString, startedAt: session.startedAt,
                    day: CalendarDay(session.startedAt, calendar: calendar), value: mean($0.sorted())
                )
            }
        }
    }

    private struct RunSeries: Hashable {
        let source: DataSourceKind
        let isTreadmill: Bool
    }

    /// Average heart rate of long enough runs near the median pace. Sources, and treadmill and outdoor running, are
    /// never pooled: only the series with most days is used.
    private static func runHeartRate(
        _ runs: [RunActivity], excluding excluded: Set<CalendarDay>, calendar: Calendar
    ) -> [Observation] {
        let eligible = runs.filter { run in
            guard let heartRate = run.averageHeartRate, heartRate.isFinite, heartRate > 0 else { return false }
            return run.durationSeconds.isFinite && run.durationSeconds >= minimumRunSeconds
                && run.distanceMeters.isFinite && run.distanceMeters > 0
                && !excluded.contains(CalendarDay(run.startedAt, calendar: calendar))
        }
        let series = Dictionary(grouping: eligible) {
            RunSeries(source: $0.source, isTreadmill: $0.kind == .treadmill)
        }
        let dayCount = { (runs: [RunActivity]) in
            Set(runs.map { CalendarDay($0.startedAt, calendar: calendar) }).count
        }
        let main = series.max { lhs, rhs in
            let (left, right) = (dayCount(lhs.value), dayCount(rhs.value))
            if left != right { return left < right }
            return (lhs.key.source.rawValue, lhs.key.isTreadmill ? 1 : 0)
                < (rhs.key.source.rawValue, rhs.key.isTreadmill ? 1 : 0)
        }?.value ?? []
        let pace = { (run: RunActivity) in run.durationSeconds / run.distanceMeters * 1_000 }
        guard let usual = PerformanceComparison.median(main.map(pace)) else { return [] }
        return main.sorted { $0.startedAt < $1.startedAt }.compactMap { run in
            guard let heartRate = run.averageHeartRate, abs(pace(run) - usual) <= usual * paceTolerance
            else { return nil }
            return Observation(
                id: run.id, startedAt: run.startedAt, day: CalendarDay(run.startedAt, calendar: calendar),
                value: heartRate, pace: pace(run)
            )
        }
    }

    private static func mean(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }
}

extension CycleHistory {
    /// Every length flagged for a probably missed log, not only the latest ones: patterns read all cycles. The
    /// latest keep the flag the cycle screen asks about; an older one is compared with its own neighbours, up to
    /// three before it, in a window of `recentCycles` lengths.
    var patternLengths: [Length] {
        var result = lengths
        for index in 0..<max(0, lengths.count - Self.recentCycles) {
            let start = max(0, index - Self.recentCycles / 2)
            let neighbourhood = Array(lengths[start..<start + Self.recentCycles])
            result[index].isProbablyMissedLog = Self.flagged(neighbourhood)[index - start].isProbablyMissedLog
        }
        return result
    }
}
