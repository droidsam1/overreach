import Domain
import Foundation
import SwiftData
import Testing

@testable import Persistence

@Suite("Cycle log storage")
struct CycleLogStoreTests {
    private func day(_ day: Int) -> CalendarDay { CalendarDay(year: 2026, month: 12, day: day) }

    private func check(_ store: any CycleLogRepository) async throws {
        let first = CycleDayLog(
            day: day(2), flow: .light, isPeriodStart: true, symptoms: CycleSymptoms(cramps: 2), lhTest: .negative,
            bleedingSigns: [.largeClots], note: "note", longCycle: .realCycle, sessionOption: .byEffort
        )
        try await store.save(CycleDayLog(day: day(2), flow: .heavy))
        try await store.save(first)  // replaces the day
        try await store.save(CycleDayLog(day: day(5), flow: .noFlow))
        try await store.save(CycleDayLog(day: day(9)))
        #expect(try await store.cycleLogs(in: day(1)...day(5)) == [first, CycleDayLog(day: day(5), flow: .noFlow)])

        try await store.deleteCycleLog(on: day(5))
        #expect(try await store.cycleLogs(in: day(1)...day(31)).map(\.day) == [day(2), day(9)])

        try await store.deleteAllCycleLogs()
        #expect(try await store.cycleLogs(in: day(1)...day(31)).isEmpty)
    }

    @Test func swiftDataSavesReplacesAndDeletes() async throws {
        try await check(SwiftDataStore.make(container: try PersistenceContainer.make(inMemory: true)))
    }

    @Test func inMemorySavesReplacesAndDeletes() async throws {
        try await check(InMemoryStore())
    }

    @Test func aStoreWrittenBeforeTheCycleLogStillOpens() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")
        let checkIn = CheckIn(day: day(2), energy: 4)
        try writeOldStore(at: url, checkIn: checkIn)

        let store = SwiftDataStore.make(container: try PersistenceContainer.make(url: url))

        #expect(try await store.checkIn(for: day(2)) == checkIn)
        try await store.save(CycleDayLog(day: day(2), flow: .light))
        #expect(try await store.cycleLogs(in: day(1)...day(3)).count == 1)
    }

    private func writeOldStore(at url: URL, checkIn: CheckIn) throws {
        let schema = Schema([
            SessionRecord.self, ExerciseRecord.self, CheckInRecord.self, ProfileRecord.self,
            ProgressionSettingsRecord.self, RoutineRecord.self,
        ])
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        let context = ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
        context.insert(CheckInRecord(dayKey: checkIn.day.description, payload: try JSONEncoder().encode(checkIn)))
        try context.save()
    }
}
