import Analytics
import Domain
import Foundation
import Testing
@testable import TrainingServices

@Suite("Confirmed marathon return context")
struct PostMarathonReturnTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return value
    }()
    private let sunday = CalendarDay(year: 2026, month: 12, day: 6)

    private func day(_ offset: Int) -> CalendarDay { sunday.adding(days: offset, calendar: calendar) }

    private func race(_ offset: Int = 0, distance: Double = 42_195, kind: RunActivity.Kind? = .race) -> RunActivity {
        RunActivity(id: "marathon", source: .garmin, startedAt: day(offset).startDate(in: calendar),
                    durationSeconds: 14_400, distanceMeters: distance, kind: kind)
    }

    private func profile(race run: RunActivity, completed: Bool = true, extra: [PlannedRun] = []) -> AthleteProfile {
        let event = PlannedRun(day: day(0), purpose: .race,
                               completion: completed ? PlannedRunCompletion(run) : nil)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([event] + extra)
        return AthleteProfile(goal: goal)
    }

    private func assessment(
        _ profile: AthleteProfile, runs: [RunActivity], on offset: Int,
        checkIns: [CheckIn] = [], restDays: Set<CalendarDay> = []
    ) -> PostMarathonReturn.Assessment? {
        guard let goal = profile.goal else { return nil }
        return PostMarathonReturn.assess(
            .init(goal: goal, runs: runs, checkIns: checkIns, restDays: restDays),
            today: day(offset), now: day(offset).startDate(in: calendar).addingTimeInterval(86_000), calendar: calendar
        )
    }

    @Test func confirmsOnlyLinkedRoadMarathonAndExcludesOtherEvents() {
        let run = race()
        let confirmed = profile(race: run)
        #expect(assessment(confirmed, runs: [run], on: 0) != nil)
        #expect(assessment(confirmed, runs: [race(distance: 30_000)], on: 0) == nil)
        #expect(assessment(confirmed, runs: [race(kind: .training)], on: 0) == nil)
        #expect(assessment(profile(race: run, completed: false), runs: [run], on: 0) == nil)
        #expect(assessment(confirmed, runs: [], on: 0) == nil)
    }

    @Test func windowUsesFinishDayAndStopsAfterDaySeven() {
        let run = race()
        let profile = profile(race: run)
        #expect(assessment(profile, runs: [run], on: 0)?.dayNumber == 0)
        #expect(assessment(profile, runs: [run], on: 7)?.dayNumber == 7)
        #expect(assessment(profile, runs: [run], on: 8) == nil)
        #expect(assessment(profile, runs: [run], on: -1) == nil)
    }

    @Test func earlyAndLaterOptionsRespectRestAndSymptoms() throws {
        let run = race()
        let profile = profile(race: run)
        #expect(assessment(profile, runs: [run], on: 1)?.options == [.comfortableWalkOrRest])
        #expect(assessment(profile, runs: [run], on: 3)?.options == [
            .familiarEasy(minutes: nil), .comfortableWalkOrRest
        ])
        #expect(assessment(profile, runs: [run], on: 3, restDays: [day(3)])?.options == [.restDay])
        #expect(assessment(profile, runs: [run], on: 3,
                           checkIns: [CheckIn(day: day(2), isSick: true)])?.options == [.comfortableWalkOrRest])
        let pain = LocalizedPain(zone: .knee, limitsMovement: true)
        #expect(assessment(profile, runs: [run], on: 3,
                           checkIns: [CheckIn(day: day(3), localizedPain: pain)])?.options == [.comfortableWalkOrRest])
    }

    @Test func reportsUpcomingQualityRunConflict() throws {
        let run = race()
        let intervals = PlannedRun(day: day(4), purpose: .intervals, durationMinutes: 45)
        let profile = profile(race: run, extra: [intervals])
        let result = try #require(assessment(profile, runs: [run], on: 2))
        #expect(result.conflicts == [.hardRun(id: intervals.id, day: day(4), purpose: .intervals)])
    }
}
