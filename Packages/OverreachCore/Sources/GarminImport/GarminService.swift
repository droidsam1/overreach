import Domain
import Foundation

/// The person's key as kept in secure storage (the Keychain on the iPhone).
public struct GarminStoredKey: Codable, Hashable, Sendable {
    public var value: String
    public var lifetime: GarminKeyLifetime
    public var savedAt: Date

    public init(value: String, lifetime: GarminKeyLifetime, savedAt: Date) {
        self.value = value
        self.lifetime = lifetime
        self.savedAt = savedAt
    }
}

/// Secure storage for the key (synchronised through the person's iCloud Keychain, so it survives updates,
/// reinstalls and a new iPhone) and for the token (this device only).
public protocol GarminSecretStore: Sendable {
    func loadKey() async -> GarminStoredKey?
    func saveKey(_ key: GarminStoredKey) async throws
    func loadToken() async -> GarminToken?
    func saveToken(_ token: GarminToken?) async
    func deleteAll() async
}

/// The Garmin account and the Garmin metrics source in one place (ADR-0022). Pure Swift: the iPhone supplies the
/// Keychain, URLSession and a file; tests supply fakes.
public actor GarminService: GarminAccount, MetricsSource, ActivitySource, RecordedStrengthSource, RunningTrackSource,
    GarminBackupStore {
    public nonisolated let kind: DataSourceKind = .garmin
    /// A sync older than this runs again when the app reads metrics (launch, foreground, Today).
    public static let autoSyncInterval: TimeInterval = 30 * 60
    /// Pages of activities per window, as a safety limit.
    static let maximumActivityPages = 10

    private let diagnostics: any DiagnosticSink
    private let client: GarminClient
    private let secrets: any GarminSecretStore
    private let cacheStore: any GarminCacheStore
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    private var cache: GarminCache?
    private var running: Task<GarminSyncSummary, any Error>?
    private var cacheWrite: Task<Void, any Error>?

    public init(
        transport: any GarminTransport,
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal(),
        secrets: any GarminSecretStore,
        cache: any GarminCacheStore,
        clock: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current,
        sleep: @escaping @Sendable (TimeInterval) async -> Void = { seconds in
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
        }
    ) {
        self.diagnostics = diagnostics
        self.client = GarminClient(transport: transport, clock: clock, sleep: sleep)
        self.secrets = secrets
        self.cacheStore = cache
        self.clock = clock
        self.calendar = calendar
    }

    // MARK: GarminAccount

    public func connection() async -> GarminConnectionInfo? {
        guard let key = await secrets.loadKey() else { return nil }
        let expires = calendar.date(byAdding: .day, value: key.lifetime.rawValue, to: key.savedAt) ?? key.savedAt
        let lastSync = await loadCache().lastSync
        return GarminConnectionInfo(connectedAt: key.savedAt, keyExpiresAt: expires, lastSync: lastSync)
    }

    public func connect(key: String, lifetime: GarminKeyLifetime) async throws(GarminAccountError) {
        let attempt = DiagnosticAttempt(.garminCredentials, sink: diagnostics)
        guard let value = Self.normalized(key) else {
            await attempt.finish(.failed(reason: .notConfigured))
            throw .keyLooksWrong
        }
        let token: GarminToken
        do {
            token = try await client.mintToken(key: value)
        } catch {
            await attempt.finish(.failed(reason: Self.diagnosticFailure(error)))
            throw error
        }
        do {
            try await secrets.saveKey(GarminStoredKey(value: value, lifetime: lifetime, savedAt: clock()))
        } catch {
            await attempt.finish(.failed(reason: .persistence))
            throw .storageFailed
        }
        await secrets.saveToken(token)
        await attempt.finish(.succeeded)
    }

    public func sync(
        progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) async throws(GarminAccountError) -> GarminSyncSummary {
        // One sync at a time: a second caller waits for the first instead of asking Garmin twice.
        if let running { return try await syncResult(running) }
        let task = Task {
            defer { running = nil }
            let attempt = DiagnosticAttempt(.garminSync, sink: diagnostics)
            do {
                let (result, persisted) = try await performSync(id: attempt.id, progress: progress)
                let outcome: DiagnosticOutcome
                if result.skippedRecords > 0 || !persisted {
                    outcome = .partial
                } else {
                    outcome = result.decodedRecords == 0 ? .empty : .succeeded
                }
                await attempt.finish(outcome, counts: DiagnosticCounts(
                    decoded: result.decodedRecords, skipped: result.skippedRecords
                ))
                return result
            } catch {
                await attempt.finish(.failed(reason: Self.diagnosticFailure(error)))
                throw error
            }
        }
        running = task
        return try await syncResult(task)
    }

    private func syncResult(_ task: Task<GarminSyncSummary, any Error>) async throws(GarminAccountError)
        -> GarminSyncSummary {
        do {
            return try await task.value
        } catch let error as GarminAccountError {
            throw error
        } catch {
            throw .garminUnavailable
        }
    }

    public func disconnect() async {
        await secrets.deleteAll()
    }

    // MARK: MetricsSource

    /// Available while a key is saved or anything was imported before (imported data stays after disconnecting).
    public func isAvailable() async -> Bool {
        if await secrets.loadKey() != nil { return true }
        let snapshot = await backupSnapshot()
        return !snapshot.isEmpty
    }

    public func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        await syncIfDue()
        return await loadCache().metrics.filter { range.contains($0.day) }
    }

    public func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        let failure = await syncIfDue()
        let runs = await loadCache().runs.filter { $0.startedAt >= start && $0.startedAt <= end }
        if runs.isEmpty, let failure { throw failure }
        return runs
    }

    public func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] {
        let failure = await syncIfDue()
        let cached = await loadCache().cardio
        if cached == nil, let failure { throw failure }
        return (cached ?? []).filter { $0.startedAt >= start && $0.startedAt <= end }
    }

    /// The existing FIT cache is read locally. Sync and activity-list reads own downloads.
    public func runningTrack(for run: RunActivity) async -> RunningTrack? {
        guard run.source == .garmin else { return nil }
        return await loadCache().runningTracks?[run.id]?.track
    }

    /// Strength workouts recorded on the watch, to pair with logged sessions (`StrengthActivityMatching`).
    public func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] {
        await syncIfDue()
        return await loadCache().strength.filter { $0.startedAt >= start && $0.startedAt <= end }
    }

    // MARK: ActivitySource

    /// Daily step totals from the cached summaries, alongside walking and hiking activities.
    public func dailyActivity(in range: ClosedRange<CalendarDay>) async throws -> [DailyActivity] {
        let failure = await syncIfDue()
        let cache = await loadCache()
        var steps: [CalendarDay: Int] = [:]
        for metrics in cache.metrics where range.contains(metrics.day) {
            if let count = metrics.steps { steps[metrics.day] = count }
        }
        let walks = Dictionary(grouping: (cache.walks ?? []).map(\.walk)) { CalendarDay($0.start, calendar: calendar) }
        let days = Set(steps.keys).union(walks.keys.filter { range.contains($0) })
        if days.isEmpty, cache.walks == nil, let failure { throw failure }
        return days.sorted().map { day in
            DailyActivity(day: day, steps: steps[day], walks: (walks[day] ?? []).sorted { $0.start < $1.start })
        }
    }

    // MARK: Backup

    public func backupSnapshot() async -> GarminBackup {
        await loadCache().backup
    }

    public func restoreBackup(_ backup: GarminBackup) async throws {
        _ = await loadCache()
        // A sync can be working from an older snapshot. Apply the backup after it publishes its result.
        while let running {
            _ = try? await running.value
        }
        try await saveCache((cache ?? GarminCache()).restoring(backup))
    }

    private func saveCache(_ snapshot: GarminCache) async throws {
        cache = snapshot
        let previous = cacheWrite
        let store = cacheStore
        let write = Task {
            _ = try? await previous?.value
            try await store.save(snapshot)
        }
        cacheWrite = write
        try await write.value
    }

    // MARK: Sync

    @discardableResult
    private func syncIfDue() async -> GarminAccountError? {
        guard await secrets.loadKey() != nil else { return nil }
        let lastSync = await loadCache().lastSync
        do {
            if let running {
                _ = try await syncResult(running)
            } else if lastSync.map({ clock().timeIntervalSince($0) < Self.autoSyncInterval }) != true {
                _ = try await sync { _ in }
            }
            return nil
        } catch {
            return error
        }
    }

    private func performSync(
        id: UUID, progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) async throws(GarminAccountError) -> (GarminSyncSummary, Bool) {
        let credentials = DiagnosticAttempt(.garminCredentials, sink: diagnostics, id: id)
        guard let key = await secrets.loadKey() else {
            await credentials.finish(.failed(reason: .notConfigured))
            throw .notConnected
        }
        await credentials.finish(.succeeded)
        if await client.currentToken == nil, let saved = await secrets.loadToken() {
            await client.restore(saved)
        }
        let cache = await loadCache()
        let today = CalendarDay(clock(), calendar: calendar)
        let range = GarminSyncPlan.range(lastSynced: cache.lastSyncedDay, today: today, calendar: calendar)
        // Fetch the bounded activity history once more when an older cache lacks newly imported fields.
        let needsHistory = cache.walks == nil || cache.refreshedCardioHistory != true
            || cache.refreshedRunPerformanceMetadata != true
        let activityDays = needsHistory ? GarminSyncPlan.firstSyncDays : GarminSyncPlan.activityRefetchDays
        var requests = GarminSyncPlan.requests(for: range, activityDays: activityDays, calendar: calendar)
        var done = 0
        progress(GarminSyncProgress(completed: 0, total: requests.count))

        var records = GarminSyncRecords()
        var index = 0
        while index < requests.count {
            let endpoint = requests[index]
            index += 1
            let request = DiagnosticAttempt(.garminRequest, sink: diagnostics, id: id)
            let data: Data
            do {
                data = try await client.data(for: endpoint, key: key.value)
                await request.finish(data.isEmpty ? .empty : .succeeded)
            } catch {
                await request.finish(.failed(reason: Self.diagnosticFailure(error)))
                throw error
            }
            let parsing = DiagnosticAttempt(.garminParsing, sink: diagnostics, id: id)
            let previousSkipped = records.skipped
            do {
                if let next = try records.decode(data, endpoint: endpoint) { requests.append(next) }
            } catch {
                await parsing.finish(.failed(reason: .decoding))
                throw .garminUnavailable
            }
            await parsing.finish(records.skipped > previousSkipped ? .partial : .succeeded)
            done += 1
            progress(GarminSyncProgress(completed: done, total: requests.count))
        }

        let metrics = GarminMapping.dailyMetrics(
            hrv: records.hrv, sleep: records.sleep, summaries: records.summaries, vo2Max: records.vo2Max
        )
        let activities = Array(records.activitiesByID.values)
        var runs = GarminMapping.runs(activities)
        let strength = GarminMapping.strengthActivities(activities)
        let walks = GarminMapping.walks(activities)
        let enrichment = try await withLaps(runs, cached: cache.runs, key: key.value, id: id)
        runs = enrichment.runs
        let imported = GarminBackup(
            metrics: metrics, runs: runs, strength: strength, walks: walks,
            cardio: GarminMapping.cardioActivities(activities)
        )
        var updated = cache.merging(imported, range: range, at: clock(), calendar: calendar)
        if !enrichment.reachedRateLimit {
            updated.runningTracks = await withRunningTracks(updated, today: today, key: key.value, id: id)
        }
        // Reads can still use the in-memory sync result if this cache write fails.
        let persistence = DiagnosticAttempt(.garminPersistence, sink: diagnostics, id: id)
        let persisted: Bool
        do {
            try await saveCache(updated)
            persisted = true
            await persistence.finish(.succeeded)
        } catch {
            persisted = false
            await persistence.finish(.failed(reason: .persistence))
        }
        await secrets.saveToken(await client.currentToken)
        return (GarminSyncSummary(
            days: metrics.count,
            hrvNights: Set(records.hrv.filter { $0.lastNightAverage != nil }.map(\.day)).count,
            sleepNights: Set(records.sleep.filter { $0.sleepSeconds != nil }.map(\.day)).count,
            runs: runs.count,
            strengthWorkouts: strength.count,
            skippedRecords: records.skipped,
            decodedRecords: records.hrv.count + records.sleep.count + records.summaries.count
                + records.vo2Max.count + activities.count
        ), persisted)
    }

    /// Fetches the laps of the newest recent runs that have none yet, within the request budget
    /// (`GarminSyncPlan.maximumLapRequests`). Garmin saying it has none is remembered (empty laps) so it is not asked
    /// again; a failure stops the fetching but not the sync, and those runs are tried again on the next one.
    /// Only a rejected key ends the sync, as for any other request.
    private func withLaps(
        _ runs: [RunActivity], cached: [RunActivity], key: String, id: UUID
    ) async throws(GarminAccountError) -> (runs: [RunActivity], reachedRateLimit: Bool) {
        let known = Set(cached.filter { $0.laps != nil }.map(\.id))
        let oldest = clock().addingTimeInterval(-Double(GarminSyncPlan.lapRefreshDays) * 86_400)
        let wanted = runs.filter { $0.laps == nil && !known.contains($0.id) && $0.startedAt >= oldest }
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(GarminSyncPlan.maximumLapRequests)
        var laps: [String: [RunLap]] = [:]
        var reachedRateLimit = false
        for run in wanted {
            do {
                let data = try await optionalData(for: .activitySplits(id: run.id), key: key, id: id)
                let parsing = DiagnosticAttempt(.garminParsing, sink: diagnostics, id: id)
                do {
                    laps[run.id] = try data.map(GarminDecoding.laps(from:)) ?? []
                    await parsing.finish(laps[run.id]?.isEmpty == true ? .empty : .succeeded)
                } catch {
                    await parsing.finish(.failed(reason: .decoding))
                    laps[run.id] = []
                }
            } catch .keyRejected {
                throw .keyRejected
            } catch {
                reachedRateLimit = error == .rateLimited
                break
            }
        }
        let enriched = runs.map { run in
            var run = run
            if let found = laps[run.id] { run.laps = found }
            return run
        }
        return (enriched, reachedRateLimit)
    }

    private func withRunningTracks(
        _ cache: GarminCache, today: CalendarDay, key: String, id: UUID
    ) async -> [String: GarminTrackCache] {
        let now = clock()
        let oldest = today.adding(days: 1 - GarminSyncPlan.trackHistoryDays, calendar: calendar)
            .startDate(in: calendar)
        let recent = cache.runs.filter { run in
            run.startedAt >= oldest && run.startedAt <= now && !run.id.isEmpty
                && run.id.utf8.allSatisfy { (48...57).contains($0) }
        }
        let retainedIDs = Set(recent.map(\.id))
        var stored = (cache.runningTracks ?? [:]).filter { retainedIDs.contains($0.key) }
        let wanted = recent.filter { stored[$0.id]?.needsDownload(at: now) != false }
            .sorted { ($0.startedAt, $0.id) > ($1.startedAt, $1.id) }
            .prefix(GarminSyncPlan.maximumFITRequests)
        for run in wanted {
            do {
                let data = try await optionalData(for: .activityFIT(id: run.id), key: key, id: id)
                let parsing = DiagnosticAttempt(.garminParsing, sink: diagnostics, id: id)
                let decoded: RunningTrack?
                if let data {
                    do {
                        decoded = try GarminFITArchive.track(from: data)
                        await parsing.finish(decoded == nil ? .empty : .succeeded)
                    } catch {
                        decoded = nil
                        await parsing.finish(.failed(reason: .decoding))
                    }
                } else {
                    decoded = nil
                    await parsing.finish(.empty)
                }
                let retryAfter = calendar.date(byAdding: .day, value: 7, to: now) ?? now
                stored[run.id] = decoded.flatMap(GarminTrackCache.init(track:))
                    ?? GarminTrackCache(retryAfter: retryAfter)
            } catch {
                // A request failure ends optional fetches for this sync. Summary data is still saved.
                break
            }
        }
        return stored
    }

    private func optionalData(for endpoint: GarminEndpoint, key: String, id: UUID)
        async throws(GarminAccountError) -> Data? {
        let request = DiagnosticAttempt(.garminRequest, sink: diagnostics, id: id)
        do {
            let data = try await client.dataIfServed(for: endpoint, key: key)
            await request.finish(data?.isEmpty == false ? .succeeded : .empty)
            return data
        } catch {
            await request.finish(.failed(reason: Self.diagnosticFailure(error)))
            throw error
        }
    }

    private static func diagnosticFailure(_ error: any Error) -> DiagnosticFailure {
        guard let error = error as? GarminAccountError else { return .unknown }
        switch error {
        case .notConnected, .keyLooksWrong: return .notConfigured
        case .keyRejected: return .unauthorized
        case .offline: return .transport
        case .rateLimited: return .rateLimited
        case .storageFailed: return .persistence
        case .garminUnavailable: return .unavailable
        }
    }

    private func loadCache() async -> GarminCache {
        if let cache { return cache }
        var loaded = await cacheStore.load() ?? GarminCache()
        if let cache { return cache }
        loaded.removeDuplicateActivities()
        cache = loaded
        return loaded
    }

    /// The key as pasted, without spaces, line breaks or quotes around it; nil when it cannot be a key (empty, a link,
    /// a sentence). Garmin decides the rest.
    static func normalized(_ pasted: String) -> String? {
        let key = pasted.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'`")))
        guard (16...2_048).contains(key.count), !key.contains("://"),
            key.unicodeScalars.allSatisfy({ !CharacterSet.whitespacesAndNewlines.contains($0) })
        else { return nil }
        return key
    }
}
