import Domain
import Foundation
import Testing
import TrainingServices
@testable import TrendsPresentation

@Suite("Cycle patterns screen")
@MainActor
struct CyclePatternsModelTests {
    private static let cycles = 12

    /// Period starts every 28 days, with symptoms every other day: strong in the 5 days before the next period.
    private static func logs(cycles: Int = cycles) -> [CycleDayLog] {
        let first = 28 * cycles + 2
        return (0...first).reversed().compactMap { ago in
            let dayOfCycle = (first - ago) % 28
            if dayOfCycle == 0 { return periodStart(ago) }
            guard dayOfCycle >= 5, dayOfCycle % 2 == 1 else { return nil }
            let severity = dayOfCycle >= 23 ? 3 : 1 - (dayOfCycle / 2) % 2
            return CycleDayLog(day: cycleDay(ago), symptoms: CycleSymptoms(cramps: severity))
        }
    }

    private func model(
        _ store: CycleLogStore, profile: AthleteProfile = cycleProfile(), sources: [any MetricsSource] = []
    ) -> CyclePatternsModel {
        let loader = TrainingRecordLoader(
            sources: sources, activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: LoggedCycleSource(health: MissingHealth(), logs: store),
            cycleLogs: store
        )
        return CyclePatternsModel(
            training: .init(loader: loader), profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
    }

    private func state(_ model: CyclePatternsModel) async -> CyclePatternsModel.State {
        await model.load()
        return model.state
    }

    @Test func aResultHeldByTwoReviewsIsGroupedWithItsSpreadAndCycles() async throws {
        let state = await state(model(CycleLogStore(Self.logs())))
        guard case .ready(let screen) = state else { throw CycleTestFailure() }
        let group = try #require(screen.groups.first)
        #expect(group.title == "Difference")
        let row = try #require(group.rows.first)
        #expect(row.name == "Symptom severity")
        #expect(row.estimate?.hasPrefix("Before the period minus other days: +") == true)
        #expect(row.estimate?.contains("spread ±") == true)
        // The latest review, not every cycle so far.
        #expect(row.count == "Cycles compared: 9")
        #expect(row.exploratory == nil)
        // Outcomes without records have no result and are only named.
        #expect(screen.pending?.contains("Sleep duration") == true)
        #expect(screen.pending?.contains("Symptom severity") == false)
    }

    @Test func anExploratoryOutcomeIsNeverADifference() async throws {
        let store = CycleLogStore(Self.logs())
        let nights = (0...340).map { ago in
            var night = DailyMetrics(day: cycleDay(ago), sources: [.appleHealth])
            let dayOfCycle = (338 - ago) % 28
            night.sleepSeconds = (dayOfCycle >= 23 ? 520.0 : 400 + Double(ago % 3)) * 60
            return night
        }
        let state = await state(model(store, sources: [PatternNights(nights: nights)]))
        guard case .ready(let screen) = state else { throw CycleTestFailure() }
        let group = try #require(screen.groups.first { $0.rows.contains { $0.id == "sleep" } })
        #expect(group.title == "Cannot tell yet")
        #expect(group.rows.first { $0.id == "sleep" }?.exploratory == "Exploratory: never labelled a difference.")
    }

    @Test func fewCyclesConcludeNothing() async {
        let state = await state(model(CycleLogStore(Self.logs(cycles: 5))))
        guard case .notEnough(let message) = state else { return #expect(Bool(false), "\(state)") }
        #expect(message.contains("at least 9 complete cycles"))
        #expect(message.hasSuffix("So far: 5."))
    }

    @Test(arguments: [CycleTrackingMode.hormonalContraception, .off])
    func outsideANaturalCycleNothingIsRead(mode: CycleTrackingMode) async {
        let state = await state(model(CycleLogStore(Self.logs()), profile: cycleProfile(mode)))
        if mode == .off {
            #expect(state == .trackingOff)
        } else {
            #expect(state == .notNaturalCycle("Patterns are read only in a natural cycle."))
        }
    }

    @Test func aFailedReadConcludesNothing() async {
        let failed = CyclePatternsModel.State.failed(
            "Some of your records could not be read, so no pattern is concluded."
        )
        let store = CycleLogStore(Self.logs())
        await store.fail(reads: true)
        #expect(await state(model(store)) == failed)
        // Any other source failing does the same, not only the cycle log.
        let broken = model(CycleLogStore(Self.logs()), sources: [PatternNights(nights: [], fails: true)])
        #expect(await state(broken) == failed)
    }
}

private struct PatternNights: MetricsSource {
    let kind = DataSourceKind.appleHealth
    var nights: [DailyMetrics]
    var fails = false

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if fails { throw CycleTestFailure() }
        return nights.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}
