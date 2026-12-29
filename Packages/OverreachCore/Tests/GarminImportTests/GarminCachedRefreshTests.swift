import Domain
import Foundation
@testable import GarminImport
import Testing

private actor BlockedGarmin: GarminTransport {
    let base = FakeGarmin()
    let started: AsyncStream<Void>
    private let signal: AsyncStream<Void>.Continuation
    private var gate: CheckedContinuation<Void, Never>?
    private var released = false

    init() {
        (started, signal) = AsyncStream<Void>.makeStream()
    }

    func send(_ request: GarminHTTPRequest) async throws -> GarminHTTPResponse {
        if request.method == "GET", !released {
            await withCheckedContinuation { continuation in
                gate = continuation
                signal.yield(())
            }
        }
        return try await base.send(request)
    }

    func release() {
        released = true
        gate?.resume()
        gate = nil
    }
}

@Suite("Garmin cached refresh")
struct GarminCachedRefreshTests {
    private let key = GarminStoredKey(value: "valid-key-0123456789", lifetime: .oneYear, savedAt: fixtureNow)

    @Test func cachedReadsReturnWhileSyncIsBlockedAndPublishOnCompletion() async throws {
        let transport = BlockedGarmin()
        let cache = MemoryCache()
        let day = CalendarDay(year: 2026, month: 1, day: 8)
        await cache.save(GarminCache(lastSync: fixtureNow.addingTimeInterval(-3600), metrics: [DailyMetrics(day: day)]))
        let service = GarminService(transport: transport, secrets: MemorySecrets(key: key), cache: cache,
                                    clock: { fixtureNow }, calendar: utcCalendar, sleep: { _ in })
        let updates = await service.updates()
        #expect(try await service.dailyMetrics(in: day...day).count == 1)
        #expect(try await service.runs(from: .distantPast, to: .distantFuture).isEmpty)
        _ = try await service.dailyActivity(in: day...day)
        _ = await service.strengthActivities(from: .distantPast, to: .distantFuture)
        _ = try await service.cardioActivities(from: .distantPast, to: .distantFuture)
        for await _ in transport.started { break }
        await transport.release()
        for await _ in updates { break }
        #expect(!(try await service.runs(from: .distantPast, to: .distantFuture)).isEmpty)
    }

    @Test func optionalRateLimitsDelayTheNextAutomaticSync() async throws {
        let garmin = FakeGarmin()
        let clock = TestClock(fixtureNow)
        await garmin.respond(to: "/splits", with: GarminHTTPResponse(status: 429, retryAfter: 7_200))
        let service = makeService(garmin: garmin, secrets: MemorySecrets(key: key), clock: clock)
        _ = try await service.sync { _ in }
        let count = await garmin.requests.count
        clock.advance(GarminService.autoSyncInterval + 1)
        let day = CalendarDay(year: 2026, month: 1, day: 8)
        _ = try await service.dailyMetrics(in: day...day)
        #expect(await garmin.requests.count == count)
    }

    @Test func failuresBackOffWithoutCacheAndAfterTheIntervalRetry() async throws {
        let garmin = FakeGarmin()
        let clock = TestClock(fixtureNow)
        let service = makeService(garmin: garmin, secrets: MemorySecrets(key: key), clock: clock)
        await garmin.setOffline(true)
        let day = CalendarDay(year: 2026, month: 1, day: 8)
        await #expect(throws: GarminAccountError.offline) { try await service.dailyMetrics(in: day...day) }
        let count = await garmin.requests.count
        await #expect(throws: GarminAccountError.offline) {
            try await service.runs(from: .distantPast, to: .distantFuture)
        }
        #expect(await garmin.requests.count == count)
        clock.advance(GarminService.failureBackoff + 1)
        await garmin.setOffline(false)
        #expect(!(try await service.dailyMetrics(in: day...day)).isEmpty)
    }
}
