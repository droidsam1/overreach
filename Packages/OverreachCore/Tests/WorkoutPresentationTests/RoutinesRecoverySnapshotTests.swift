import Domain
import Fixtures
import Foundation
import Testing
import TrainingServices
import WorkoutPresentation

/// Counts range and per-day reads apart. Each range read takes the next answer; the last one repeats.
private actor CountingCheckIns: CheckInRepository {
    struct Unavailable: Error {}

    private var ranges: [Result<[CheckIn], Unavailable>]
    private let today: Result<CheckIn?, Unavailable>
    private(set) var rangeReads: [ClosedRange<CalendarDay>] = []
    private(set) var dayReads = 0

    init(_ ranges: [Result<[CheckIn], Unavailable>], today: Result<CheckIn?, Unavailable> = .success(nil)) {
        self.ranges = ranges
        self.today = today
    }

    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        rangeReads.append(range)
        let answer = ranges.count > 1 ? ranges.removeFirst() : ranges.first ?? .success([])
        return try answer.get().filter { range.contains($0.day) }
    }

    func checkIn(for day: CalendarDay) async throws -> CheckIn? {
        dayReads += 1
        return try today.get()
    }

    func save(_ checkIn: CheckIn) async throws {}
}

private struct ShortSleep: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let day: CalendarDay
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [.appleHealth])
        metrics.sleepSeconds = 5 * 3_600
        return [metrics]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

/// The plan follow-up in Train reads recovery from the same snapshot as the readiness light (issue #890).
@MainActor
@Suite("Plan follow-up recovery snapshot")
struct RoutinesRecoverySnapshotTests {
    private let upper = Routine(name: "Upper")
    private let lower = Routine(name: "Lower")
    /// Monday; today is the Friday, with a session of the block still due.
    private let start = CalendarDay(year: 2027, month: 1, day: 4)

    private func calendar(_ zone: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .current
        return calendar
    }

    private func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar()) }

    private func sick(_ offset: Int) -> CheckIn { CheckIn(day: day(offset), isSick: true) }

    private func well(_ offset: Int) -> CheckIn { CheckIn(day: day(offset), isSick: false) }

    private func model(
        _ checkIns: CountingCheckIns, usesLoader: Bool = true, zone: String = "UTC", hour: Double = 18
    ) async throws -> RoutinesModel {
        let calendar = calendar(zone)
        let sessions = [0, 2].map {
            let startedAt = day($0).startDate(in: calendar).addingTimeInterval(12 * 3_600)
            return StrengthSession(name: "Upper", startedAt: startedAt, routineID: upper.id)
        }
        let store = TestStore(sessions: sessions, routines: [upper, lower])
        let block = TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 6, isDeclared: true, name: "Strength",
            routineIDs: [upper.id, lower.id]
        )
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let now = day(4).startDate(in: calendar).addingTimeInterval(hour * 3_600)
        let loader = TrainingRecordLoader(
            sources: [ShortSleep(day: day(4))], activity: [], checkIns: checkIns, workouts: store, exercises: store,
            recordedStrength: nil, routines: store, progression: store, cycle: nil
        )
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store, checkIns: checkIns,
            training: usesLoader ? loader : nil, calendar: calendar, clock: { now }
        )
        await model.load()
        return model
    }

    private let rest = "You logged being ill. Rest until the symptoms ease, then come back gradually."
    private let easier = "Keep Upper easy today."

    private func proposals(_ model: RoutinesModel) -> [String] { model.planChecks.map(\.text) }

    @Test func oneReadServesReadinessAndTheFollowUp() async throws {
        let checkIns = CountingCheckIns([.success([sick(3), well(4)]), .failure(.init())])
        let model = try await model(checkIns)

        #expect(proposals(model) == [rest])
        #expect(await checkIns.rangeReads.count == 1)
        #expect(await checkIns.dayReads == 0)
    }

    @Test func illnessTodayOrYesterdayRestsAndOlderIllnessLeavesTodaysLight() async throws {
        let today = try await model(CountingCheckIns([.success([sick(4)])]))
        #expect(proposals(today) == [rest])

        let twoDaysAgo = try await model(CountingCheckIns([.success([sick(2), well(4)])]))
        #expect(proposals(twoDaysAgo) == [easier])

        let empty = CountingCheckIns([.success([])])
        #expect(proposals(try await model(empty)) == [easier])
        #expect(await empty.rangeReads.count == 1)
        #expect(await empty.dayReads == 0)
    }

    @Test func partialHistoryWithoutTodaysAnswerStillCountsYesterday() async throws {
        let checkIns = CountingCheckIns([.success([sick(3)])])

        #expect(proposals(try await model(checkIns)) == [rest])
        #expect(await checkIns.rangeReads.count == 1)
        #expect(await checkIns.dayReads == 0)
    }

    @Test func aFailedRangeKeepsTodaysAnswerFromThePerDayFallback() async throws {
        let ill = CountingCheckIns([.failure(.init())], today: .success(sick(4)))
        #expect(proposals(try await model(ill)) == [rest])
        #expect(await ill.rangeReads.count == 1)
        #expect(await ill.dayReads == 1)

        let fine = CountingCheckIns([.failure(.init())], today: .success(well(4)))
        #expect(proposals(try await model(fine)) == [easier])
    }

    @Test func failedReadsProposeNothingFromRecovery() async throws {
        let checkIns = CountingCheckIns([.failure(.init())], today: .failure(.init()))
        let model = try await model(checkIns)

        #expect(model.planChecks.isEmpty)
        #expect(model.upNext?.title == "Upper")
        #expect(await checkIns.rangeReads.count == 1)
        #expect(await checkIns.dayReads == 1)
    }

    @Test func aReloadReadsOneNewSnapshotAndDropsTheOldProposal() async throws {
        let checkIns = CountingCheckIns([.success([sick(3)]), .success([well(3), well(4)])])
        let model = try await model(checkIns)
        #expect(proposals(model) == [rest])

        await model.load()

        #expect(proposals(model) == [easier])
        #expect(await checkIns.rangeReads.count == 2)
        #expect(await checkIns.dayReads == 0)
    }

    @Test(arguments: [0.5, 23.5])
    func yesterdayFollowsTheLocalCalendarDay(hour: Double) async throws {
        // Half past midnight in Madrid is still the previous day in UTC.
        let yesterday = try await model(
            CountingCheckIns([.success([sick(3)])]), zone: "Europe/Madrid", hour: hour
        )
        #expect(proposals(yesterday) == [rest])

        let older = try await model(CountingCheckIns([.success([sick(2)])]), zone: "Europe/Madrid", hour: hour)
        #expect(proposals(older) == [easier])
    }

    @Test func withoutALoaderTheModelReadsYesterdayAndTodayItself() async throws {
        let ill = CountingCheckIns([.success([sick(3)])])
        #expect(proposals(try await model(ill, usesLoader: false)) == [rest])
        #expect(await ill.rangeReads == [day(3)...day(4)])

        let older = CountingCheckIns([.success([sick(2)])])
        #expect(try await model(older, usesLoader: false).planChecks.isEmpty)

        let failed = CountingCheckIns([.failure(.init())])
        #expect(try await model(failed, usesLoader: false).planChecks.isEmpty)
    }
}
