import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Cycle history")
@MainActor
struct CycleHistoryModelTests {
    private func statistics(
        _ logs: [CycleDayLog] = [], profile: AthleteProfile = cycleProfile(), health: (any CycleSource)? = nil
    ) async throws -> CycleHistoryModel.Statistics {
        let store = CycleLogStore(logs)
        let model = CycleHistoryModel(
            cycle: LoggedCycleSource(health: health, logs: store), logs: store,
            profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
        await model.load()
        guard case .ready(let statistics) = model.state else { throw CycleTestFailure() }
        return statistics
    }

    /// Starts 91, 63, 33 and 4 days ago: lengths 28, 30 and 29.
    private let threeCycles = [periodStart(91), periodStart(63), periodStart(33), periodStart(4)]

    @Test func noDataShowsNoSection() async throws {
        let statistics = try await statistics()
        #expect(statistics.isEmpty)
        #expect(statistics.medianCycleLength == nil && statistics.medianBleedingLength == nil)
        #expect(statistics.rangeHits == nil)
        #expect(statistics.regularity == "Regularity appears after 3 complete cycles that are not left out.")
    }

    @Test func oneCycleShowsItsLengthButNoHits() async throws {
        let statistics = try await statistics([periodStart(32), periodStart(4)])
        #expect(statistics.cycles.map(\.days) == [28])
        #expect(statistics.cycles.map(\.bleedingDays) == [1])
        #expect(statistics.medianCycleLength == "Median cycle: 28 days, from 1 cycle")
        #expect(statistics.rangeHits == nil)
    }

    @Test func threeCyclesShowMediansHitsAndRegularity() async throws {
        let symptoms = CycleDayLog(day: cycleDay(2), symptoms: CycleSymptoms(cramps: 3, headache: 0))
        let statistics = try await statistics(threeCycles + [symptoms])
        #expect(statistics.medianCycleLength == "Median cycle: 29 days, from 3 cycles")
        #expect(statistics.medianBleedingLength == "Median period: 1 day")
        #expect(statistics.rangeHits == "Within the estimated range: 2 of 2 cycles")
        #expect(statistics.regularity == "Regular cycles")
        #expect(statistics.symptoms == [.init(name: "Cramps", days: 1)])
    }

    @Test func lengthsOutOfRangeAloneAreNotCalledIrregular() async throws {
        // Three lengths of 40 days: out of range but steady.
        let statistics = try await statistics(
            [periodStart(124), periodStart(84), periodStart(44), periodStart(4)]
        )
        #expect(statistics.regularity == "Outside the usual range")
        #expect(statistics.regularityEvidence?.hasPrefix("Evidence: ") == true)
    }

    @Test func variableLengthsAreCalledIrregular() async throws {
        let statistics = try await statistics(
            [periodStart(98), periodStart(73), periodStart(38), periodStart(4)]
        )
        #expect(statistics.regularity == "Irregular cycles")
    }

    @Test func noLabelMeansNoEvidenceLevel() async throws {
        #expect(try await statistics().regularityEvidence == nil)
    }

    @Test func neverRegularBesideAReferral() async throws {
        let signs = CycleDayLog(day: cycleDay(2), bleedingSigns: [.stopsActivities])
        let statistics = try await statistics(threeCycles + [signs])
        #expect(statistics.regularity == nil && statistics.regularityEvidence == nil)
    }

    @Test func aProbablyMissedLogIsMarkedAndLeftOut() async throws {
        let logs = [periodStart(116), periodStart(88), periodStart(60), periodStart(4)]
        let statistics = try await statistics(logs)
        #expect(statistics.cycles.map { $0.exclusion != nil } == [false, false, true])
        #expect(statistics.medianCycleLength == "Median cycle: 28 days, from 2 cycles")
    }

    @Test func theBarsAreSpokenInWords() async throws {
        let statistics = try await statistics(threeCycles)
        #expect(statistics.chartSummary == "Lengths of 3 cycles, from 28 to 30 days. Latest: 29 days.")
        #expect(statistics.cycles.first?.detail == "28 days, period of 1 day")
        // The bar label is the start date without its year.
        let first = try #require(statistics.cycles.first)
        #expect(first.start.hasPrefix(first.axisLabel) && first.start != first.axisLabel)
        #expect(statistics.longestBar == 30)
    }

    @Test func otherModesShowOnlySymptoms() async throws {
        let symptoms = CycleDayLog(day: cycleDay(2), symptoms: CycleSymptoms(fatigue: 1))
        let statistics = try await statistics(
            threeCycles + [symptoms], profile: cycleProfile(.hormonalContraception)
        )
        #expect(statistics.cycles.isEmpty && statistics.regularity == nil && statistics.rangeHits == nil)
        #expect(statistics.symptoms == [.init(name: "Fatigue", days: 1)])
        #expect(statistics.emptyText.hasPrefix("Cycle lengths are shown only for a natural cycle."))
    }

    @Test func aFailedHealthReadShowsNoLengths() async throws {
        let statistics = try await statistics(threeCycles, health: BrokenHealth())
        #expect(statistics.cycles.isEmpty && statistics.regularity == nil && statistics.medianCycleLength == nil)
        #expect(statistics.notice != nil)
    }
}
