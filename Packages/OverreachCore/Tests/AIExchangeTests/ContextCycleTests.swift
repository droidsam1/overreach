import AIExchange
import Domain
import Foundation
import Testing

@Suite("Cycle data in the shared context")
struct ContextCycleTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 11, day: 21)

    private func day(_ ago: Int) -> CalendarDay { today.adding(days: -ago, calendar: calendar) }

    private var logs: [CycleDayLog] {
        var logs = [94, 66, 38, 10].map { CycleDayLog(day: day($0), flow: .medium, isPeriodStart: true) }
        logs.append(CycleDayLog(
            day: day(1), symptoms: CycleSymptoms(cramps: 2), lhTest: .positive, bleedingSigns: [.largeClots],
            note: "private"
        ))
        return logs
    }

    private func cycle(
        _ logs: [CycleDayLog], mode: CycleTrackingMode = .naturalCycle, isComplete: Bool = true
    ) -> ContextPack.Cycle? {
        var profile = AthleteProfile()
        profile.cycleTracking = mode
        profile.birthYear = 1996
        let events = CycleLogMerge.events(health: [], logs: logs)
        return ContextCycleBuilder.build(
            profile: profile, reading: CycleReading(events: events, isComplete: isComplete), logs: logs,
            period: day(27)...today, calendar: calendar
        )
    }

    @Test func dayPhaseRegularityAndSymptomsWithoutAnythingElse() throws {
        let summary = try #require(cycle(logs))
        #expect(summary.cycleDay == 11)
        #expect(summary.estimatedPhase == "follicular")
        #expect(summary.symptoms?.map(\.cramps) == [2])
        // A logged sign calls for no label of "regular".
        let quiet = logs.map { log in
            var copy = log
            copy.bleedingSigns = nil
            return copy
        }
        #expect(cycle(quiet)?.regularity == "regular")
        let json = try #require(String(data: JSONEncoder().encode(summary), encoding: .utf8))
        for word in ["lhTest", "fertile", "largeClots", "private", "flow"] {
            #expect(!json.localizedCaseInsensitiveContains(word))
        }
    }

    @Test func anLHTestChangesNothingShared() {
        let untested = logs.map { log in
            var copy = log
            copy.lhTest = nil
            return copy
        }
        #expect(cycle(logs) == cycle(untested))
    }

    @Test func outsideANaturalCycleOnlySymptomsAndNothingWhenOff() {
        let hormonal = cycle(logs, mode: .hormonalContraception)
        #expect(hormonal?.cycleDay == nil && hormonal?.estimatedPhase == nil && hormonal?.regularity == nil)
        #expect(hormonal?.symptoms?.count == 1)
        #expect(cycle(logs, isComplete: false)?.cycleDay == nil)
        #expect(cycle(logs, mode: .off) == nil)
    }

    @Test func nothingAboutTheCycleLeavesUnlessIncluded() throws {
        var profile = AthleteProfile()
        profile.cycleTracking = .naturalCycle
        var pack = ContextPackBuilder.build(
            ContextInput(profile: profile), period: day(27)...today, now: Date(timeIntervalSince1970: 1_795_000_000),
            calendar: calendar
        )
        pack.cycle = cycle(logs)

        let shared = pack.selectingMetrics(Set(ContextMetricGroup.allCases), cycle: false)
        #expect(shared.cycle == nil)
        let json = try #require(String(data: ContextMessage.json(shared), encoding: .utf8))
        #expect(!json.localizedCaseInsensitiveContains("cycle"))

        let included = pack.selectingMetrics([], cycle: true)
        #expect(try ContextMessage.decode(ContextMessage.json(included)).cycle == pack.cycle)
    }
}
