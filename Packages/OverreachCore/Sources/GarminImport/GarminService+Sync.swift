import Domain
import Foundation

extension GarminService {
    func performSync(
        id: UUID, progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) async throws(GarminAccountError) -> (GarminSyncSummary, Bool) {
        let key = try await syncCredentials(id: id)
        let cache = await loadCache()
        let today = CalendarDay(clock(), calendar: calendar)
        let range = GarminSyncPlan.range(lastSynced: cache.lastSyncedDay, today: today, calendar: calendar)
        // Fetch the bounded activity history once more when an older cache lacks newly imported fields.
        let needsHistory = cache.walks == nil || cache.refreshedCardioHistory != true
            || cache.refreshedRunPerformanceMetadata != true
        let activityDays = needsHistory ? GarminSyncPlan.firstSyncDays : GarminSyncPlan.activityRefetchDays
        let requests = GarminSyncPlan.requests(for: range, activityDays: activityDays, calendar: calendar)
        let records = try await fetchRecords(requests, key: key.value, id: id, progress: progress)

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

    private func syncCredentials(id: UUID) async throws(GarminAccountError) -> GarminStoredKey {
        let credentials = DiagnosticAttempt(.garminCredentials, sink: diagnostics, id: id)
        guard let key = await secrets.loadKey() else {
            await credentials.finish(.failed(reason: .notConfigured))
            throw .notConnected
        }
        await credentials.finish(.succeeded)
        if await client.currentToken == nil, let saved = await secrets.loadToken() {
            await client.restore(saved)
        }
        return key
    }

    private func fetchRecords(
        _ initial: [GarminEndpoint], key: String, id: UUID, progress: @escaping @Sendable (GarminSyncProgress) -> Void
    ) async throws(GarminAccountError) -> GarminSyncRecords {
        var requests = initial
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
                data = try await client.data(for: endpoint, key: key)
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

        return records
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

    static func diagnosticFailure(_ error: any Error) -> DiagnosticFailure {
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
}
