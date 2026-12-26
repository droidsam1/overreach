import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

@MainActor
@Suite("Today: calendar week strength progress")
struct TodayCalendarStrengthTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()
    private func day(_ number: Int) -> CalendarDay { CalendarDay(year: 2026, month: 12, day: number) }
    private var now: Date { day(25).startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func model(scheduleFriday: Bool, recentRunPain: Bool = false) async throws -> (TodayModel, Routine) {
        let routineA = Routine(name: "A")
        let routineB = Routine(name: "B")
        func finished(_ routine: Routine, _ number: Int) -> StrengthSession {
            let start = day(number).startDate(in: calendar).addingTimeInterval(8 * 3_600)
            return StrengthSession(name: routine.name, startedAt: start, endedAt: start.addingTimeInterval(3_600),
                                   routineID: routine.id)
        }
        let block = TrainingBlock(focus: .strength, start: day(9), plannedWeeks: 4, isDeclared: true,
                                  routineIDs: [routineA.id, routineB.id], sessionsPerWeek: 2,
                                  minSessionsPerWeek: 2, maxSessionsPerWeek: 3)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([PlannedRun(day: day(27), purpose: .easy, isOptional: true)])
        if recentRunPain {
            let previousDay = day(24)
            var completion = PlannedRunCompletion(RunActivity(
                id: "easy", source: .garmin, startedAt: previousDay.startDate(in: calendar),
                durationSeconds: 900, distanceMeters: 2_000
            ))
            completion.painAfter = true
            goal.setRunningSchedule([PlannedRun(day: previousDay, purpose: .easy, completion: completion,
                                                isOptional: true)])
        }
        if scheduleFriday {
            goal.setStrengthSchedule([
                PlannedStrength(day: day(22), routineID: routineB.id),
                PlannedStrength(day: day(24), routineID: routineA.id),
                PlannedStrength(day: day(25), routineID: routineB.id),
            ])
        }
        let sessions = [finished(routineB, 22), finished(routineA, 24)]
        let store = TestStore(sessions: sessions, routines: [routineA, routineB])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let model = TodayModel(sources: [CalendarRestedSource(day: day(25))], checkIns: CheckInStore(),
                               profiles: store, workouts: store,
                               routines: store, calendar: calendar, format: Format(locale: Locale(identifier: "en_US")))
        await model.load(now: now)
        return (model, routineB)
    }

    @Test func undatedStrengthDoesNotOverrideTheCalendarGoal() async throws {
        let (model, _) = try await model(scheduleFriday: false)
        let week = try #require(model.yourWeek)
        #expect(model.readinessLevel == .green)
        #expect(week.fraction == 1 && week.strengthSegment == 1 && week.runSegment == 0)
        #expect(week.summary == "2 of 2 sessions")
        #expect(model.heroTitle == "Weekly strength goal complete.")
        #expect(model.heroReason.hasPrefix("B can be done "))
        #expect(model.nextAction == .rest)
        #expect(model.primaryActionTitle() == "Rest today")
    }

    @Test func completedStrengthKeepsTheRecoveryQuestionBesideItsCheckInAction() async throws {
        let (model, _) = try await model(scheduleFriday: false, recentRunPain: true)
        #expect(model.yourWeek?.summary == "2 of 2 sessions")
        #expect(model.heroTitle == "Weekly strength goal complete.")
        #expect(model.heroReason == "Did the pain get worse or change your stride on your last run?")
        #expect(model.primaryActionTitle() == "Check in")
    }

    @Test func explicitlyScheduledFridayStrengthRemainsAvailable() async throws {
        let (model, routineB) = try await model(scheduleFriday: true)
        let week = try #require(model.yourWeek)
        #expect(model.readinessLevel == .green)
        #expect(week.fraction == 2.0 / 3 && week.strengthSegment == 2.0 / 3 && week.runSegment == 0)
        #expect(model.heroTitle == "Train as planned.")
        #expect(model.nextAction == .startStrength(routineB))
        #expect(model.primaryActionTitle() == "Start B")
    }
}

private struct CalendarRestedSource: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let day: CalendarDay
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [.appleHealth])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}
