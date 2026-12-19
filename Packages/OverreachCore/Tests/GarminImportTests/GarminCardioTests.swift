import Domain
import Fixtures
import Foundation
@testable import GarminImport
import HistoryPresentation
import Testing

@Suite("Garmin cycling and swimming")
struct GarminCardioTests {
    @MainActor
    @Test(arguments: [false, true])
    func legacyCacheBackfillsAndHistoryShowsEachSportOnce(afterPartialRestore: Bool) async throws {
        let garmin = FakeGarmin()
        let cache = MemoryCache()
        let key = GarminStoredKey(value: "valid-key-0123456789", lifetime: .oneYear, savedAt: fixtureNow)
        let oldCache = GarminCache(
            lastSyncedDay: CalendarDay(fixtureNow, calendar: utcCalendar), cardio: nil,
            refreshedRunPerformanceMetadata: true
        )
        let serialized = try JSONEncoder().encode(oldCache)
        await cache.save(try JSONDecoder().decode(GarminCache.self, from: serialized))
        let page = [
            activity(id: 1, type: "road_biking", duration: 3_600, distance: 18_000, heartRate: 139),
            activity(id: 2, type: "indoor_cycling", duration: 1_800, heartRate: 153),
            activity(id: 3, type: "lap_swimming", duration: 1_200, distance: 1_000),
            activity(id: 4, type: "open_water_swimming", duration: 1_500, distance: 1_300),
            activity(id: 5, type: "virtual_ride", duration: 900),
            activity(id: 6, type: "swim_to_bike_transition", duration: 60),
            activity(id: 7, type: "swimming", duration: 0)
        ]
        await garmin.setActivityPage(start: 0, body: try JSONSerialization.data(withJSONObject: page))
        if afterPartialRestore {
            let restorer = makeService(garmin: garmin, cache: cache)
            let ride = CardioActivity(
                id: "1", source: .garmin, kind: .cycling, startedAt: fixtureNow, durationSeconds: 2_400
            )
            try await restorer.restoreBackup(GarminBackup(cardio: [ride]))
            #expect(try await restorer.cardioActivities(from: .distantPast, to: fixtureNow) == [ride])
        }
        let service = makeService(garmin: garmin, secrets: MemorySecrets(key: key), cache: cache)
        _ = try await service.sync { _ in }
        _ = try await service.sync { _ in }

        let requests = await garmin.requests.filter { $0.path.hasPrefix("/activitylist-service") }
        #expect(requests.first?.path.contains("startDate=2025-11-10") == true)
        #expect(requests.last?.path.contains("startDate=2026-01-02") == true)
        let imported = try await service.cardioActivities(from: .distantPast, to: fixtureNow)
        #expect(imported.map(\.kind) == [.cycling, .indoorCycling, .swimming, .swimming, .indoorCycling])
        #expect(imported.first?.averageHeartRate == 139)
        #expect(imported.first?.distanceMeters == 18_000)
        #expect(imported.first { $0.id == "2" }?.distanceMeters == nil)
        #expect(try await service.runs(from: .distantPast, to: fixtureNow).isEmpty)

        let store = TestStore()
        let model = HistoryModel(
            workouts: store, exercises: store, routines: store,
            runSources: [service], calendar: utcCalendar, clock: { fixtureNow }
        )
        await model.load()
        #expect(model.rows.count == 5)
        model.activityFilter = .cycling
        #expect(model.rows.count == 3)
        model.activityFilter = .swimming
        #expect(model.rows.count == 2)
    }

    private func activity(
        id: Int, type: String, duration: Int, distance: Int? = nil, heartRate: Int? = nil
    ) -> [String: Any] {
        var item: [String: Any] = [
            "activityId": id, "activityType": ["typeKey": type], "startTimeGMT": "2026-01-08 07:00:00",
            "duration": duration
        ]
        item["distance"] = distance
        item["averageHR"] = heartRate
        return item
    }
}
