import Domain
import Foundation

/// What was imported, kept on the device between launches so the app does not ask Garmin every time.
public struct GarminCache: Codable, Hashable, Sendable {
    public var lastSync: Date?
    public var lastSyncedDay: CalendarDay?
    public var metrics: [DailyMetrics]
    public var runs: [RunActivity]
    public var strength: [RecordedStrengthActivity]
    /// Walking and hiking activities (ADR-0010). `nil` in a cache written before walks were imported: the next sync
    /// then fetches the activities of the whole first-sync window again, so the walking baseline has its history.
    public var walks: [GarminWalk]?
    public var cardio: [CardioActivity]?
    /// Whether this cache has synced the bounded cardio history from Garmin. A backup can contain only part of it.
    var refreshedCardioHistory: Bool?
    /// Absent in caches that still need the elapsed-time metadata from the bounded first-sync activity window.
    public var refreshedRunPerformanceMetadata: Bool?
    /// Nil in caches saved before original activity tracks were downloaded.
    var runningTracks: [String: GarminTrackCache]?

    public init(
        lastSync: Date? = nil, lastSyncedDay: CalendarDay? = nil, metrics: [DailyMetrics] = [],
        runs: [RunActivity] = [], strength: [RecordedStrengthActivity] = [], walks: [GarminWalk]? = [],
        cardio: [CardioActivity]? = [], refreshedRunPerformanceMetadata: Bool? = nil
    ) {
        self.lastSync = lastSync
        self.lastSyncedDay = lastSyncedDay
        self.metrics = metrics
        self.runs = runs
        self.strength = strength
        self.walks = walks
        self.cardio = cardio
        self.refreshedRunPerformanceMetadata = refreshedRunPerformanceMetadata
        runningTracks = nil
    }

    /// Days older than this are dropped: enough for the readiness baselines and a year of trends.
    public static let retentionDays = 400

    private enum CodingKeys: String, CodingKey {
        case lastSync, lastSyncedDay, metrics, runs, strength, walks, cardio
        case refreshedCardioHistory, refreshedRunPerformanceMetadata, runningTracks
    }

    /// The HRV fields of a cache written before ADR-0025, which kept one value per night in `hrvNightlyAverageMs`,
    /// labelled `hrvMetric` since ADR-0024 and unlabelled before it.
    private struct LegacyHRV: Decodable {
        var hrvNightlyAverageMs: Double?
        var hrvMetric: HRVMetric?
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastSync = try container.decodeIfPresent(Date.self, forKey: .lastSync)
        lastSyncedDay = try container.decodeIfPresent(CalendarDay.self, forKey: .lastSyncedDay)
        runs = try container.decodeIfPresent([RunActivity].self, forKey: .runs) ?? []
        strength = try container.decodeIfPresent([RecordedStrengthActivity].self, forKey: .strength) ?? []
        walks = try container.decodeIfPresent([GarminWalk].self, forKey: .walks)
        cardio = try container.decodeIfPresent([CardioActivity].self, forKey: .cardio)
        refreshedCardioHistory = try container.decodeIfPresent(Bool.self, forKey: .refreshedCardioHistory)
        refreshedRunPerformanceMetadata = try container.decodeIfPresent(
            Bool.self, forKey: .refreshedRunPerformanceMetadata
        )
        runningTracks = try? container.decodeIfPresent([String: GarminTrackCache].self, forKey: .runningTracks)
        var metrics = try container.decodeIfPresent([DailyMetrics].self, forKey: .metrics) ?? []
        let legacy = (try? container.decodeIfPresent([LegacyHRV].self, forKey: .metrics)) ?? []
        // Only Garmin fills this cache, and Garmin only ever reported RMSSD, labelled or not.
        for index in metrics.indices where index < legacy.count && metrics[index].hrv(.rmssd) == nil {
            guard let value = legacy[index].hrvNightlyAverageMs, (legacy[index].hrvMetric ?? .rmssd) == .rmssd
            else { continue }
            metrics[index].setHRV(value, .rmssd)
        }
        self.metrics = metrics
    }

    /// Merge the records returned by a sync. Fresh records win and days with no response keep their cached values.
    func merging(
        _ imported: GarminBackup, range: ClosedRange<CalendarDay>, at date: Date, calendar: Calendar
    ) -> GarminCache {
        let oldest = range.upperBound.adding(days: -Self.retentionDays, calendar: calendar)
        let oldestDate = oldest.startDate(in: calendar)
        var merged = self
        merged.metrics = Self.merge(metrics, imported.metrics, id: \.day)
            .filter { $0.day >= oldest }
            .sorted { $0.day < $1.day }
        merged.runs = Self.mergeRuns(runs, imported.runs).filter { $0.startedAt >= oldestDate }
        merged.strength = Self.merge(strength, imported.strength, id: \.id).filter { $0.startedAt >= oldestDate }
        merged.walks = Self.merge(walks ?? [], imported.walks, id: \.id).filter { $0.walk.start >= oldestDate }
        merged.cardio = Self.merge(cardio ?? [], imported.cardio ?? [], id: \.id)
            .filter { $0.startedAt >= oldestDate }
        merged.refreshedCardioHistory = true
        merged.refreshedRunPerformanceMetadata = true
        merged.lastSync = date
        merged.lastSyncedDay = max(range.upperBound, lastSyncedDay ?? range.upperBound)
        return merged
    }

    var backup: GarminBackup {
        GarminBackup(metrics: metrics, runs: runs, strength: strength, walks: walks ?? [], cardio: cardio)
    }

    func restoring(_ backup: GarminBackup) -> GarminCache {
        var merged = self
        // The current cache can contain more recent sync results than the backup.
        merged.metrics = Self.merge(backup.metrics, metrics, id: \.day).sorted { $0.day < $1.day }
        merged.runs = Self.mergeRuns(backup.runs.filter { $0.source == .garmin }, runs)
        merged.strength = Self.merge(backup.strength.filter { $0.source == .garmin }, strength, id: \.id)
        if !backup.walks.isEmpty {
            merged.walks = Self.merge(backup.walks.filter { $0.walk.source == .garmin }, walks ?? [], id: \.id)
        }
        if let restored = backup.cardio, !restored.isEmpty {
            merged.cardio = Self.merge(restored.filter { $0.source == .garmin }, cardio ?? [], id: \.id)
        }
        return merged
    }

    private static func mergeRuns(_ previous: [RunActivity], _ latest: [RunActivity]) -> [RunActivity] {
        // A fresh list has no laps. Keep the ones already fetched for the activity.
        let knownLaps = Dictionary(previous.compactMap { run in run.laps.map { (run.id, $0) } }) { first, _ in first }
        let enriched = latest.map { run in
            var run = run
            if run.laps == nil { run.laps = knownLaps[run.id] }
            return run
        }
        return Self.merge(previous, enriched, id: \.id)
    }

    private static func merge<T, ID: Hashable>(_ old: [T], _ new: [T], id: KeyPath<T, ID>) -> [T] {
        unique(old + new, id: id)
    }

    /// Older caches may already contain repeated activity IDs from overlapping pages.
    mutating func removeDuplicateActivities() {
        runs = Self.unique(runs, id: \.id)
        strength = Self.unique(strength, id: \.id)
        walks = walks.map { Self.unique($0, id: \.id) }
        cardio = cardio.map { Self.unique($0, id: \.id) }
    }

    private static func unique<T, ID: Hashable>(_ records: [T], id: KeyPath<T, ID>) -> [T] {
        var seen: Set<ID> = []
        return Array(records.reversed().filter { seen.insert($0[keyPath: id]).inserted }.reversed())
    }
}

public protocol GarminCacheStore: Sendable {
    func load() async -> GarminCache?
    func save(_ cache: GarminCache) async throws
}
