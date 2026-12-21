import Analytics
import Domain
import Foundation
import Testing

struct NearbyRunMatchingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 3_600) ?? .gmt
        return calendar
    }()
    private let saturday = CalendarDay(year: 2026, month: 12, day: 12)
    private var sunday: CalendarDay { saturday.adding(days: 1, calendar: calendar) }
    private var now: Date { saturday.startDate(in: calendar).addingTimeInterval(14 * 3_600) }

    private func run(id: String = "watch", offset: TimeInterval = -3_600) -> RunActivity {
        RunActivity(id: id, source: .garmin, startedAt: now.addingTimeInterval(offset),
                    durationSeconds: 2_080, distanceMeters: 4_570)
    }

    private func find(_ entries: [PlannedRun], runs: [RunActivity]? = nil) -> NearbyRunMatching.Matches {
        NearbyRunMatching.find(schedule: entries, runs: runs ?? [run()], now: now, calendar: calendar)
    }

    @Test func optionalEasyRunCanBeDoneTheDayBefore() {
        let entry = PlannedRun(day: sunday, purpose: .easy, durationMinutes: 28, isOptional: true)
        let result = find([entry])
        #expect(result.automatic[entry.id]?.startedAt == run().startedAt)
        #expect(result.suggested.isEmpty)
    }

    @Test func intervalWorkAndRecoveriesMustMatchTwoDaysAhead() {
        let target = PlannedRun(
            day: sunday.adding(days: 1, calendar: calendar), purpose: .intervals, durationMinutes: 30,
            prescription: .init(repetitions: 3, recoverySeconds: 60, intensityBasis: nil, intensityTarget: nil,
                                structure: .init(workSeconds: 240))
        )
        var activity = run()
        activity.laps = [300, 240, 60, 240, 60, 240, 300].map { RunLap(distanceMeters: 500, durationSeconds: $0) }
        #expect(find([target], runs: [activity]).automatic[target.id] != nil)
        let other = PlannedRun(
            day: sunday, purpose: .intervals, durationMinutes: 30,
            prescription: .init(repetitions: 3, recoverySeconds: 120, intensityBasis: nil, intensityTarget: nil,
                                structure: .init(workSeconds: 240))
        )
        #expect(find([other, target], runs: [activity]).automatic[target.id] != nil)
        activity.laps?[2].durationSeconds = 120
        #expect(find([target], runs: [activity]).automatic.isEmpty)
    }

    @Test func ambiguousOrOccupiedStrengthDaysArePreserved() {
        let routine = UUID()
        let session = StrengthSession(name: "Lift", startedAt: now.addingTimeInterval(-600), endedAt: now)
        var lift = session
        lift.routineID = routine
        let first = PlannedStrength(day: sunday, routineID: routine)
        let second = PlannedStrength(day: sunday.adding(days: 1, calendar: calendar), routineID: routine)
        let rest = PlannedStrength(day: saturday)
        for schedule in [[first, second], [rest, second], [PlannedStrength(day: sunday, routineID: UUID())]] {
            #expect(EarlyCompletion.strength(schedule, sessions: [lift], now: now, calendar: calendar) == schedule)
        }
    }

    @Test func midnightDoesNotResolveCompetingPlans() {
        let first = PlannedRun(day: sunday, purpose: .easy, durationMinutes: 30)
        let second = PlannedRun(day: sunday.adding(days: 1, calendar: calendar), purpose: .easy, durationMinutes: 30)
        let tomorrow = sunday.startDate(in: calendar)
        for date in [now, tomorrow] {
            let links = NearbyRunMatching.find(schedule: [first, second], runs: [run()], now: date, calendar: calendar)
            #expect(links.automatic.isEmpty)
            #expect(links.suggested.count == 2)
        }
        let unique = NearbyRunMatching.find(schedule: [first], runs: [run()], now: tomorrow, calendar: calendar)
        #expect(unique.automatic[first.id] != nil)
        let delayed = NearbyRunMatching.find(schedule: [second], runs: [run()], now: tomorrow, calendar: calendar)
        #expect(delayed.automatic.isEmpty)
        #expect(delayed.suggested.first?.entry.id == second.id)
    }

    @Test func alternativesOnEitherSideOfTheMatchRequireConfirmation() {
        let sundayRun = PlannedRun(day: sunday, purpose: .easy, durationMinutes: 28)
        let saturdayRun = PlannedRun(day: saturday, purpose: .easy, durationMinutes: 30)
        let competingPlans = find([saturdayRun, sundayRun])
        #expect(competingPlans.automatic.isEmpty)
        #expect(competingPlans.suggested.map(\.entry.id) == [saturdayRun.id, sundayRun.id])

        let competingRecordings = find([sundayRun], runs: [run(), run(id: "second", offset: -9_000)])
        #expect(competingRecordings.automatic.isEmpty)
        #expect(competingRecordings.suggested.count == 2)
    }

    @Test func excludesHardDistantIncompleteAndExplicitlyUnlinkedRuns() {
        let easy = PlannedRun(day: sunday, purpose: .easy, durationMinutes: 28)
        let mismatched = PlannedRun(day: sunday, purpose: .easy, durationMinutes: 28, distanceMeters: 7_000)
        let distant = PlannedRun(day: sunday.adding(days: 2, calendar: calendar), purpose: .easy, durationMinutes: 28)
        let hard = PlannedRun(day: saturday, purpose: .tempo, durationMinutes: 28)
        let linked = PlannedRun(day: saturday, purpose: .easy, completion: PlannedRunCompletion(run()))
        #expect(find([hard]).automatic.isEmpty)
        #expect(find([hard, easy]).automatic.isEmpty)
        #expect(find([mismatched]).automatic.isEmpty)
        #expect(find([distant]).automatic.isEmpty)
        #expect(find([easy], runs: [run(offset: -60)]).automatic.isEmpty)
        #expect(find([easy.skippingAutomaticLink()]).automatic.isEmpty)
        #expect(find([linked, easy]).automatic.isEmpty)
    }
}
