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
}
