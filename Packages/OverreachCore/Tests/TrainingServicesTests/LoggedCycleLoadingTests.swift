import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

private struct OneLog: CycleLogRepository {
    let log: CycleDayLog
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        range.contains(log.day) ? [log] : []
    }
    func save(_ log: CycleDayLog) async throws {}
    func deleteCycleLog(on day: CalendarDay) async throws {}
    func deleteAllCycleLogs() async throws {}
}

private struct FailingHealth: CycleSource {
    struct Locked: Error {}
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] { throw Locked() }
}

private struct WindowedCycle: CycleSource {
    let events: [MenstrualEvent]
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        events.filter { range.contains($0.day) }
    }
}

@Suite("Logged cycle in the training record")
struct LoggedCycleLoadingTests {
    @Test func aManualEntryReachesTheLoader() async {
        let calendar = Calendar(identifier: .gregorian)
        let today = CalendarDay(year: 2026, month: 12, day: 23)
        let log = CycleDayLog(day: today.adding(days: -3, calendar: calendar), flow: .medium, isPeriodStart: true)
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: LoggedCycleSource(health: nil, logs: OneLog(log: log))
        )
        let snapshot = await loader.load(
            now: today.startDate(in: calendar), profile: AthleteProfile(cycleTracking: .naturalCycle),
            calendar: calendar
        )
        #expect(snapshot.record.cycle?.events == [
            MenstrualEvent(day: log.day, flow: .medium, isCycleStart: true, source: .manual)
        ])
    }

    @Test func withdrawalBleedingDoesNotEnterTheTrainingCycle() async {
        let stop = today.adding(days: -10, calendar: calendar)
        let log = CycleDayLog(day: stop.adding(days: 3, calendar: calendar), flow: .medium, isPeriodStart: true)
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.cyclePausedUntil = stop
        profile.contraceptionStopDay = stop
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: LoggedCycleSource(health: nil, logs: OneLog(log: log))
        )
        let snapshot = await loader.load(now: today.startDate(in: calendar), profile: profile, calendar: calendar)
        #expect(snapshot.record.cycle?.events.isEmpty == true)
        #expect(snapshot.record.cycle?.estimate(on: today, calendar: calendar) == nil)
    }

    @Test func aWithdrawalEpisodeCrossingTheTrainingWindowIsExcluded() async {
        let stop = today.adding(days: -375, calendar: calendar)
        let events = (3...10).map {
            MenstrualEvent(day: stop.adding(days: $0, calendar: calendar), flow: .medium, isCycleStart: $0 == 3)
        }
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.cyclePausedUntil = stop
        profile.contraceptionStopDay = stop
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: WindowedCycle(events: events)
        )
        let snapshot = await loader.load(now: today.startDate(in: calendar), profile: profile, calendar: calendar)
        #expect(snapshot.record.cycle?.events.isEmpty == true)
    }

    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 23)

    private func load(health: (any CycleSource)?, profile: AthleteProfile) async -> CycleContext? {
        let log = CycleDayLog(day: today.adding(days: -30, calendar: calendar), flow: .medium, isPeriodStart: true)
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: LoggedCycleSource(health: health, logs: OneLog(log: log))
        )
        return await loader.load(now: today.startDate(in: calendar), profile: profile, calendar: calendar)
            .record.cycle
    }

    @Test func baselinesReadTheLHTestsOfTheCycleLog() async {
        let start = CycleDayLog(day: today.adding(days: -15, calendar: calendar), flow: .medium, isPeriodStart: true)
        let test = CycleDayLog(day: today.adding(days: -1, calendar: calendar), lhTest: .positive)
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: LoggedCycleSource(health: nil, logs: OneLog(log: start)),
            cycleLogs: OneLog(log: test)
        )
        let context = await loader.load(
            now: today.startDate(in: calendar), profile: AthleteProfile(cycleTracking: .naturalCycle),
            calendar: calendar
        ).record.cycle
        // Counting alone, cycle day 16 is luteal; the test puts the boundary tomorrow.
        #expect(context?.estimate(on: today, calendar: calendar)?.phase == .follicular)
    }

    @Test func eventsBeforeThePauseEndAreDropped() async {
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.cyclePausedUntil = today.adding(days: -10, calendar: calendar)
        #expect(await load(health: nil, profile: profile)?.events == [])
    }

    @Test func theToggleKeepsTheCycleOutOfTheReadiness() {
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        let metrics = (0..<60).map { offset in
            var day = DailyMetrics(day: today.adding(days: -offset, calendar: calendar), sources: [.appleHealth])
            day.hrvSDNNMs = offset < 7 ? 44 : Double(55 + offset % 5)
            day.restingHeartRate = 50
            return day
        }
        let readiness = ReadinessAssessment.assess(
            today: today, history: metrics, checkIn: nil, profile: profile, cycle: nil, calendar: calendar
        )
        #expect(!readiness.reasons.contains(.hrvMayReflectCycle))
        profile.fuellingContext = nil
        let untoggled = ReadinessAssessment.assess(
            today: today, history: metrics, checkIn: nil, profile: profile, cycle: nil, calendar: calendar
        )
        #expect(untoggled.reasons.contains(.hrvMayReflectCycle))
    }

    @Test func theToggleGivesNoCycleContext() async {
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        #expect(await load(health: nil, profile: profile) == nil)
    }

    @Test func aFailedHealthReadGivesNoPhase() async throws {
        let context = try #require(
            await load(health: FailingHealth(), profile: AthleteProfile(cycleTracking: .naturalCycle))
        )
        #expect(!context.isComplete)
        #expect(context.estimate(on: today, calendar: calendar) == nil)
    }
}
