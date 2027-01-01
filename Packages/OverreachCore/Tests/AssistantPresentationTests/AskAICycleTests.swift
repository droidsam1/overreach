import AssistantPresentation
import Domain
import Fixtures
import Foundation
import Testing

private struct CycleProfiles: ProfileRepository {
    var stored: AthleteProfile
    func profile() async throws -> AthleteProfile { stored }
    func save(_ profile: AthleteProfile) async throws {}
}

private struct StoredLogs: CycleLogRepository {
    let logs: [CycleDayLog]
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        logs.filter { range.contains($0.day) }
    }
    func save(_ log: CycleDayLog) async throws {}
    func deleteCycleLog(on day: CalendarDay) async throws {}
    func deleteAllCycleLogs() async throws {}
}

@MainActor
@Suite("Ask AI with a cycle log")
struct AskAICycleTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func theCycleLogIsSharedOnlyOnOptIn() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let today = CalendarDay(now, calendar: calendar)
        let start = CycleDayLog(
            day: today.adding(days: -3, calendar: calendar), flow: .medium, isPeriodStart: true,
            symptoms: CycleSymptoms(cramps: 2)
        )
        var profile = AthleteProfile()
        profile.cycleTracking = .naturalCycle
        let store = TestStore()
        let fixedNow = now
        let model = AskAIModel(
            workouts: store, exercises: store, progression: store,
            profiles: CycleProfiles(stored: profile), routines: store,
            cycleLogs: StoredLogs(logs: [start]), clock: { fixedNow }, calendar: calendar
        )
        await model.prepare()

        let off = try #require(model.previewMessage)
        #expect(!off.contains("cramps"))
        #expect(!off.contains("cycleDay"))

        model.setIncludesCycle(true)
        let included = try #require(model.previewMessage)
        #expect(included.contains("\"cycleDay\":4"))
        #expect(included.contains("\"cramps\":2"))
    }
}
