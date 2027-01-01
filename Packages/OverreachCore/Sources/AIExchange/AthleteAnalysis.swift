import Foundation

/// A compact, deterministic analysis of a selected `overreach.context` (ADR-0055, field reference in
/// `docs/ai-exchange.md`). Every value is computed by Core rules from the context it names in `source`; nothing comes
/// from raw provider data.
///
/// Absent means the context does not hold the data, either because it was not recorded or because the athlete did not
/// share it; `missing` says which. A zero is only reported for a covered period. Like the context, these are the
/// format's own types: adding an optional field keeps `version`; renaming or removing one, or changing its meaning or
/// unit, raises it.
public struct AthleteAnalysis: Codable, Hashable, Sendable {
    public static let formatName = "overreach.analysis"
    public static let currentVersion = 1
    /// Week lengths of the summaries.
    public static let windowWeeks = [4, 8, 12, 24]

    public var format = Self.formatName
    public var version = Self.currentVersion
    public var producer: Producer
    public var source: Source
    /// The last day analysed, `YYYY-MM-DD`. Records after it are ignored.
    public var asOf: String
    /// Time zone that assigns timed records (sessions, runs) to calendar days.
    public var timeZone: String
    /// First day of each calendar week: `monday` … `sunday`.
    public var weekStart: String
    public var units = Units()
    /// The health groups the athlete shared, when the producer knows them; absent for a context read from a file.
    public var sharedGroups: [String]?
    /// One row per calendar week of the longest window, oldest first. The last one may be the partial current week.
    public var weeks: [Week]
    public var windows: [Window]
    public var plan: Plan?

    public struct Producer: Codable, Hashable, Sendable {
        public var name: String
        public var version: String?
    }

    /// The context the analysis was computed from.
    public struct Source: Codable, Hashable, Sendable {
        public var format: String
        public var version: Int
        public var generatedAt: Date
        /// The days the context covers, both included. Weeks outside it are reported as not covered.
        public var period: ContextPack.Period
    }

    public struct Units: Codable, Hashable, Sendable {
        public var weight = "kg"
        public var distance = "m"
        public var duration = "s"
        public var heartRate = "bpm"
        public var hrv = "ms"
        /// Session load: session RPE × minutes (arbitrary units).
        public var sessionLoad = "rpe·min"
    }

    public struct Week: Codable, Hashable, Sendable {
        public var start: String
        /// The last day counted: the week's last day, or `asOf` in the current week.
        public var end: String
        /// Days of the week the context covers, up to `asOf`.
        public var coveredDays: Int
        /// Fewer than 7 covered days: the current week, or a week cut by the context period. Rates leave it out.
        public var partial: Bool
        /// Counts are absent when no day of the week is covered; they are never reported as zero.
        public var strengthSessions: Int?
        public var runs: Int?
        /// Strength sessions plus runs, each counted once after deduplication.
        public var activities: Int?
        /// Distinct days with at least one strength session or run.
        public var trainingDays: Int?
        public var workingSets: Int?
        public var effectiveSets: Double?
        public var runDistanceMeters: Double?
        /// Session RPE × minutes summed over sessions with both; `sessionLoadSessions` says how many.
        public var sessionLoad: Double?
        public var sessionLoadSessions: Int?
        public var planned: Planned?
    }

    /// What the plan asked for in a week, beside what was done.
    public struct Planned: Codable, Hashable, Sendable {
        /// The active block's required strength sessions (its minimum when it gives a range).
        public var requiredStrengthSessions: Int?
        public var maximumStrengthSessions: Int?
        public var requiredRuns: Int?
        public var optionalRuns: Int?
        /// Planned runs marked completed. Optional runs never count as missed.
        public var completedRequiredRuns: Int?
        public var completedOptionalRuns: Int?

        public init(
            requiredStrengthSessions: Int? = nil, maximumStrengthSessions: Int? = nil, requiredRuns: Int? = nil,
            optionalRuns: Int? = nil, completedRequiredRuns: Int? = nil, completedOptionalRuns: Int? = nil
        ) {
            self.requiredStrengthSessions = requiredStrengthSessions
            self.maximumStrengthSessions = maximumStrengthSessions
            self.requiredRuns = requiredRuns
            self.optionalRuns = optionalRuns
            self.completedRequiredRuns = completedRequiredRuns
            self.completedOptionalRuns = completedOptionalRuns
        }
    }

    public struct Window: Codable, Hashable, Sendable {
        public var weeks: Int
        public var from: String
        public var to: String  // swiftlint:disable:this identifier_name
        public var coverage: Coverage
        public var strength: Strength
        public var muscles: [MuscleVolume]
        public var exercises: [ExerciseSummary]
        public var running: Running
        public var recovery: Recovery?
        public var pain: Pain?
        /// Data the window lacks, so a reader does not mistake an absent value for zero.
        public var missing: [Missing]
    }

    public struct Coverage: Codable, Hashable, Sendable {
        /// Weeks with all 7 days covered, the denominator of every per-week rate.
        public var completeWeeks: Int
        /// Weeks with some days covered (cut by the context period, or the current week).
        public var partialWeeks: Int
        /// Weeks with no covered day.
        public var uncoveredWeeks: Int
        public var coveredDays: Int
    }

    /// A per-week rate over complete weeks: `total / weeks`.
    public struct Rate: Codable, Hashable, Sendable {
        public var total: Double
        public var weeks: Int
        public var perWeek: Double?
        public var minimum: Double?
        public var maximum: Double?
        /// Complete weeks with nothing recorded.
        public var zeroWeeks: Int

        public init(total: Double, weeks: Int, perWeek: Double?, minimum: Double?, maximum: Double?, zeroWeeks: Int) {
            self.total = total
            self.weeks = weeks
            self.perWeek = perWeek
            self.minimum = minimum
            self.maximum = maximum
            self.zeroWeeks = zeroWeeks
        }
    }

    public struct Strength: Codable, Hashable, Sendable {
        /// Logged sessions in covered days, partial weeks included.
        public var sessions: Int
        public var sessionsPerWeek: Rate
        public var trainingDays: Int
        public var activities: Int
        public var workingSets: Int
        public var warmupSets: Int
        /// Working sets with an RPE; the denominator is `workingSets`.
        public var workingSetsWithRPE: Int
        /// Sessions a watch recorded too (heart rate and load attached; counted once).
        public var watchMatchedSessions: Int
        /// Watch strength recordings with no logged session. Not counted as sessions: they have no sets.
        public var watchUnmatchedRecordings: Int
        public var sessionLoad: Double?
        public var sessionLoadSessions: Int
        /// `sessionLoad` of the first and second half of the complete weeks, for a trend.
        public var sessionLoadEarlierPerWeek: Double?
        public var sessionLoadLaterPerWeek: Double?
        public var sources: [String]
    }

    /// Effective sets for one muscle (`effective-set-threshold`): `direct` from exercises where it is primary (1 per
    /// set), `fractional` from those where it is secondary (0.5 per set).
    public struct MuscleVolume: Codable, Hashable, Sendable {
        public var muscle: String
        public var directSets: Double
        public var fractionalSets: Double
        public var effectiveSets: Double
        public var effectiveSetsPerWeek: Double?
        public var evidenceKey: String
    }

    public struct ExerciseSummary: Codable, Hashable, Sendable {
        public var exercise: String
        /// Sessions with counted sets of this exercise.
        public var exposures: Int
        /// Sessions with working sets of this exercise that are not in `exposures`, by reason; absent when there are
        /// none. Optional, added after v1 shipped.
        public var excludedSessions: [ExcludedSessions]?
        public var workingSets: Int
        public var warmupSets: Int
        public var workingSetsWithRPE: Int
        /// The exercise is not in the context's exercise list, so its muscles are unknown and it adds no muscle volume.
        public var unmapped: Bool?
        public var firstEstimatedOneRepMax: Point?
        public var lastEstimatedOneRepMax: Point?
        public var bestEstimatedOneRepMax: Point?
        /// The app's status over the last year, from the context (`progressing`, `holding`, `stalled`,
        /// `notEnoughData`); not limited to the window.
        public var status: String?
        public var evidenceKey: String
    }

    public struct ExcludedSessions: Codable, Hashable, Sendable {
        /// `markedNotCounting` (the app left the exercise out of progression, as when it was left unfinished or done
        /// on a reduced day or under an effort cap; the context does not say which) or `noRepSets` (no working or
        /// failure set with reps), or `differentExecutionStandard` (the athlete changed range or technique).
        public var reason: String
        public var sessions: Int

        public init(reason: String, sessions: Int) {
            self.reason = reason
            self.sessions = sessions
        }
    }

    public struct Point: Codable, Hashable, Sendable {
        public var date: String
        public var kg: Double

        public init(date: String, kg: Double) {
            self.date = date
            self.kg = kg
        }
    }

    public struct Running: Codable, Hashable, Sendable {
        public var runs: Int
        public var runsPerWeek: Rate
        /// Records dropped because another source recorded the same run.
        public var duplicatesRemoved: Int
        public var distanceMeters: Double
        public var durationSeconds: Double
        /// Longest total distance of one run, walk breaks included.
        public var longestRunMeters: Double?
        /// Runs whose watch split running from walking.
        public var runsWithRunWalk: Int
        /// Distance actually running, summed over runs with a split. Not comparable with `distanceMeters`.
        public var runningDistanceMeters: Double?
        public var walkingDistanceMeters: Double?
        /// Longest running segment without a walk break, among runs with a split (`run-walk-progression`).
        public var longestContinuousRunMeters: Double?
        public var longestContinuousRunDate: String?
        /// Runs without a split: their distance is not evidence of continuous running.
        public var runsWithoutContinuityData: Int
        public var sources: [String]
        public var evidenceKey: String
    }

    public struct Recovery: Codable, Hashable, Sendable {
        /// One entry per HRV statistic. RMSSD and SDNN are on different scales and never combined (`hrv-metric-type`).
        public var hrv: [HRV]
        public var restingHeartRate: Trend?
        public var sleepSeconds: Trend?
        public var steps: Trend?
        public var sources: [String]
    }

    public struct HRV: Codable, Hashable, Sendable {
        /// `rmssd`, `sdnn` or `unknown`.
        public var metric: String
        public var trend: Trend
        public var evidenceKey: String
    }

    /// Daily values in the window: their mean, and the means of its first and second half for a trend.
    public struct Trend: Codable, Hashable, Sendable {
        public var days: Int
        public var windowDays: Int
        public var mean: Double
        public var earlierMean: Double?
        public var laterMean: Double?
    }

    public struct Pain: Codable, Hashable, Sendable {
        public var runsWithAnswers: Int
        public var runsWithoutAnswers: Int
        /// 0-10.
        public var maximumSeverityDuring: Int?
        public var maximumSeverityAfter: Int?
        public var notSettledByMorning: Int
        public var checkInsWithLocalizedPain: Int
        /// Check-ins with at least one red flag answered.
        public var checkInsWithRedFlags: Int
        public var evidenceKey: String
    }

    public struct Missing: Codable, Hashable, Sendable {
        /// `rpe`, `hrv`, `restingHeartRate`, `sleep`, `steps`, `pain`, `runWalk`, `muscleMapping`, `coverage`.
        public var key: String
        /// `notShared` (the athlete withheld the group), `notRecorded` (shared but empty) or `absent` (either).
        public var reason: String
        /// The number of records concerned, when it applies.
        public var count: Int?

        public init(key: String, reason: String, count: Int?) {
            self.key = key
            self.reason = reason
            self.count = count
        }
    }

    /// The plan in force on `asOf`, as the context shares it.
    public struct Plan: Codable, Hashable, Sendable {
        public var goal: ContextPack.Goal?
        public var activeBlock: ContextPack.Block?
        /// Planned runs from `asOf` on.
        public var upcomingRuns: [ContextPack.NextRun]?
    }
}

/// How an analysis is written to and read from a file: JSON with sorted keys and ISO 8601 dates, so the same analysis
/// gives the same bytes.
public enum AthleteAnalysisMessage {
    public static func json(_ analysis: AthleteAnalysis, prettyPrinted: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted
            ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted] : [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(analysis)
    }

    public static func decode(_ data: Data) throws -> AthleteAnalysis {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AthleteAnalysis.self, from: data)
    }
}
