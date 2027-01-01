import Domain
import Foundation
import Testing
@testable import TrainingServices

@Suite("Cycle pattern history")
struct CyclePatternHistoryTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 21)

    private func day(_ ago: Int) -> CalendarDay { today.adding(days: -ago, calendar: calendar) }

    @Test("deloads older than a year are kept, with the accepted ones")
    func oldDeloads() async throws {
        var profile = AthleteProfile()
        profile.cycleTracking = .naturalCycle
        profile.countsBreaksAutomatically = true
        profile.deloads = [DeloadRecord(start: day(900), days: 7)]
        // Twice a week, with a three-week break about two years ago.
        let sessions = stride(from: 1_000, through: 3, by: -3).filter { !(700...720).contains($0) }.map { ago in
            let start = day(ago).startDate(in: calendar).addingTimeInterval(36_000)
            return StrengthSession(
                name: "Lift", startedAt: start, endedAt: start.addingTimeInterval(3_600),
                entries: [ExerciseEntry(exerciseID: UUID(), sets: [WorkoutSet(weightKg: 100, reps: 5)])]
            )
        }
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: PatternSessions(sessions: sessions),
            exercises: nil, recordedStrength: nil, routines: nil, progression: nil, cycle: nil,
            cycleLogs: NoCycleLogs()
        )

        let history = try #require(await loader.cyclePatternHistory(
            profile: profile, now: today.startDate(in: calendar), calendar: calendar
        ))

        #expect(history.record.deloads.contains { $0.contains(day(710)) })
        #expect(history.record.deloads.contains(day(900)...day(894)))
        #expect(!history.record.deloads.contains { $0.contains(day(500)) })
    }
}

private struct PatternSessions: WorkoutRepository {
    let sessions: [StrengthSession]

    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] {
        sessions.filter { (start...end).contains($0.startedAt) }
    }
    func save(_ session: StrengthSession) async throws {}
    func save(_ sessions: [StrengthSession]) async throws {}
    func deleteSession(id: UUID) async throws {}
    func containsSession(id: UUID) async throws -> Bool { false }
    func readableSessions() async throws -> [StrengthSession] { sessions }
}

private struct NoCycleLogs: CycleLogRepository {
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] { [] }
    func save(_ log: CycleDayLog) async throws {}
    func deleteCycleLog(on day: CalendarDay) async throws {}
    func deleteAllCycleLogs() async throws {}
}
