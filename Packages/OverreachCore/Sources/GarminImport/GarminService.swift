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
public actor GarminService: GarminAccount, GarminDataUpdates, MetricsSource, ActivitySource, RecordedStrengthSource,
    RunningTrackSource, GarminBackupStore {
    public nonisolated let kind: DataSourceKind = .garmin
    /// A sync older than this runs again when the app reads metrics (launch, foreground, Today).
    public static let autoSyncInterval: TimeInterval = 30 * 60
    /// Pages of activities per window, as a safety limit.
    static let maximumActivityPages = 10

    let diagnostics: any DiagnosticSink
    let client: GarminClient
    let secrets: any GarminSecretStore
    private let cacheStore: any GarminCacheStore
    let clock: @Sendable () -> Date
    let calendar: Calendar
    private var cache: GarminCache?
    private var running: Task<GarminSyncSummary, any Error>?
    private var cacheWrite: Task<Void, any Error>?
    private var retryAfter: Date?
    private var lastFailure: GarminAccountError?
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]
    public static let failureBackoff: TimeInterval = 5 * 60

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
        return try await syncResult(startSync(progress: progress))
    }

    private func startSync(
        progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) -> Task<GarminSyncSummary, any Error> {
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
                let limit = await client.rateLimitUntil
                retryAfter = limit.flatMap { $0 > clock() ? $0 : nil }
                lastFailure = retryAfter == nil ? nil : .rateLimited
                for listener in listeners.values { listener.yield(()) }
                return result
            } catch {
                let minimumRetry = clock().addingTimeInterval(Self.failureBackoff)
                retryAfter = max(minimumRetry, await client.rateLimitUntil ?? .distantPast)
                lastFailure = error as? GarminAccountError ?? .garminUnavailable
                await attempt.finish(.failed(reason: Self.diagnosticFailure(error)))
                throw error
            }
        }
        running = task
        return task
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
        let failure = await syncIfDue()
        let snapshot = await loadCache()
        if snapshot.lastSync == nil, snapshot.metrics.isEmpty, let failure { throw failure }
        return snapshot.metrics.filter { range.contains($0.day) }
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

    /// Fails like `cardioActivities`: only when the sync failed and nothing was ever cached.
    public func readStrengthActivities(from start: Date, to end: Date) async -> RecordedStrengthReading {
        let failure = await syncIfDue()
        let cache = await loadCache()
        return RecordedStrengthReading(
            cache.strength.filter { $0.startedAt >= start && $0.startedAt <= end },
            failed: cache.cardio == nil && cache.strength.isEmpty && failure != nil
        )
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

    func saveCache(_ snapshot: GarminCache) async throws {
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

    /// Subscribers receive a signal after a successful sync publishes its cache.
    public func updates() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeListener(id) }
        }
        return stream
    }

    private func removeListener(_ id: UUID) {
        listeners[id] = nil
    }

    /// Cached reads never wait for the network. The first read waits so errors remain visible.
    private func syncIfDue() async -> GarminAccountError? {
        guard await secrets.loadKey() != nil else { return nil }
        let snapshot = await loadCache()
        let hasCache = snapshot.lastSync != nil || !snapshot.metrics.isEmpty || !snapshot.runs.isEmpty
            || !snapshot.strength.isEmpty || !(snapshot.walks ?? []).isEmpty || !(snapshot.cardio ?? []).isEmpty
        if let retryAfter, clock() < retryAfter { return hasCache ? nil : lastFailure }
        if running == nil, snapshot.lastSync.map({ clock().timeIntervalSince($0) < Self.autoSyncInterval }) == true {
            return nil
        }
        if hasCache {
            if running == nil { _ = startSync { _ in } }
            return nil
        }
        do {
            _ = try await sync { _ in }
            return nil
        } catch {
            return error
        }
    }

    func loadCache() async -> GarminCache {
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
