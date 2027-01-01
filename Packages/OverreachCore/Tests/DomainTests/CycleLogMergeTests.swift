import Domain
import Testing

private struct HealthStub: CycleSource {
    var events: [MenstrualEvent] = []
    var fails = false
    var unavailable = false
    struct Unreadable: Error {}

    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        if unavailable { throw CycleSourceUnavailable() }
        if fails { throw Unreadable() }
        return events.filter { range.contains($0.day) }
    }
}

private struct LogStub: CycleLogRepository {
    var logs: [CycleDayLog] = []
    var fails = false
    struct Unreadable: Error {}

    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        if fails { throw Unreadable() }
        return logs.filter { range.contains($0.day) }
    }
    func save(_ log: CycleDayLog) async throws {}
    func deleteCycleLog(on day: CalendarDay) async throws {}
    func deleteAllCycleLogs() async throws {}
}

@Suite("Cycle log merge with Health")
struct CycleLogMergeTests {
    private func day(_ day: Int) -> CalendarDay { CalendarDay(year: 2026, month: 12, day: day) }

    private func health(_ number: Int, start: Bool = false) -> MenstrualEvent {
        MenstrualEvent(day: day(number), flow: .medium, isCycleStart: start, source: .appleHealth)
    }

    @Test(arguments: [LoggedFlow.noFlow, .spotting])
    func noFlowAndSpottingRemoveTheDayAndNeverStartACycle(flow: LoggedFlow) {
        let log = CycleDayLog(day: day(2), flow: flow, isPeriodStart: true)
        #expect(CycleLogMerge.events(health: [health(2, start: true)], logs: [log]).isEmpty)
        #expect(CycleLogMerge.events(health: [], logs: [log]).isEmpty)
    }

    @Test(arguments: [LoggedFlow.unspecified, .light, .medium, .heavy])
    func aLoggedFlowReplacesHealth(flow: LoggedFlow) {
        let merged = CycleLogMerge.events(
            health: [health(2, start: true), health(2)], logs: [CycleDayLog(day: day(2), flow: flow)]
        )
        #expect(merged == [MenstrualEvent(day: day(2), flow: MenstrualFlow(rawValue: flow.rawValue), source: .manual)])
    }

    @Test func withoutAFlowAnswerHealthIsKeptAndTheStartIsMarked() {
        let merged = CycleLogMerge.events(
            health: [health(2), health(3)],
            logs: [
                CycleDayLog(day: day(2), isPeriodStart: true), CycleDayLog(day: day(3), note: "tired"),
                CycleDayLog(day: day(5), isPeriodStart: true), CycleDayLog(day: day(1))
            ]
        )
        #expect(merged == [
            health(2, start: true), health(3),
            MenstrualEvent(day: day(5), flow: .unspecified, isCycleStart: true, source: .manual)
        ])
    }

    @Test func theSourceMergesAndSortsByDay() async throws {
        let source = LoggedCycleSource(
            health: HealthStub(events: [health(7)]), logs: LogStub(logs: [CycleDayLog(day: day(4), flow: .light)])
        )
        #expect(try await source.menstrualEvents(in: day(1)...day(9)).map(\.day) == [day(4), day(7)])
    }

    @Test func withoutHealthOnlyTheLogIsRead() async throws {
        let source = LoggedCycleSource(health: nil, logs: LogStub(logs: [CycleDayLog(day: day(4), flow: .light)]))
        #expect(try await source.menstrualEvents(in: day(1)...day(9)).map(\.source) == [.manual])
    }

    @Test func aFailingHealthSourceStillReturnsTheManualEvents() async throws {
        let source = LoggedCycleSource(
            health: HealthStub(fails: true), logs: LogStub(logs: [CycleDayLog(day: day(4), flow: .heavy)])
        )
        #expect(try await source.menstrualEvents(in: day(1)...day(9)).map(\.day) == [day(4)])
    }

    @Test func aFailingHealthSourceWithNothingLoggedIsNotReadAsNoBleeding() async {
        let source = LoggedCycleSource(health: HealthStub(fails: true), logs: LogStub())
        await #expect(throws: HealthStub.Unreadable.self) {
            try await source.menstrualEvents(in: day(1)...day(9))
        }
    }

    @Test(arguments: [[], [CycleDayLog(day: CalendarDay(year: 2026, month: 12, day: 4), flow: .light)]])
    func withoutHealthOnThisInstallTheLogIsTheWholePicture(logs: [CycleDayLog]) async throws {
        let source = LoggedCycleSource(health: HealthStub(unavailable: true), logs: LogStub(logs: logs))
        let reading = try await source.cycleReading(in: day(1)...day(9))
        #expect(reading.isComplete)
        #expect(reading.events.map(\.day) == logs.map(\.day))
        #expect(try await source.menstrualEvents(in: day(1)...day(9)) == reading.events)
    }

    @Test(arguments: [[], [CycleDayLog(day: CalendarDay(year: 2026, month: 12, day: 4), flow: .light)]])
    func aFailedReadIsIncomplete(logs: [CycleDayLog]) async throws {
        let source = LoggedCycleSource(health: HealthStub(fails: true), logs: LogStub(logs: logs))
        let reading = try await source.cycleReading(in: day(1)...day(9))
        #expect(!reading.isComplete)
        #expect(reading.events.map(\.day) == logs.map(\.day))
    }

    @Test func aFailedLogReadKeepsTheHealthEvents() async throws {
        let source = LoggedCycleSource(health: HealthStub(events: [health(7)]), logs: LogStub(fails: true))
        let reading = try await source.cycleReading(in: day(1)...day(9))
        #expect(!reading.isComplete)
        #expect(reading.events.map(\.day) == [day(7)])
        let empty = LoggedCycleSource(health: nil, logs: LogStub(fails: true))
        await #expect(throws: LogStub.Unreadable.self) {
            try await empty.cycleReading(in: day(1)...day(9))
        }
    }
}
