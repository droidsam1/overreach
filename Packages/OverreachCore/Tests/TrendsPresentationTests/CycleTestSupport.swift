import Domain
import Foundation

let cycleCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return calendar
}()

let cycleToday = CalendarDay(year: 2026, month: 11, day: 21)

func cycleDay(_ ago: Int) -> CalendarDay { cycleToday.adding(days: -ago, calendar: cycleCalendar) }

/// A logged period start `ago` days before today.
func periodStart(_ ago: Int) -> CycleDayLog {
    CycleDayLog(day: cycleDay(ago), flow: .medium, isPeriodStart: true)
}

struct CycleTestFailure: Error {}

actor CycleLogStore: CycleLogRepository {
    private(set) var stored: [CalendarDay: CycleDayLog]
    private var failsReads = false
    private var failsWrites = false

    init(_ logs: [CycleDayLog] = []) {
        stored = Dictionary(logs.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
    }

    func fail(reads: Bool = false, writes: Bool = false) {
        failsReads = reads
        failsWrites = writes
    }

    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        if failsReads { throw CycleTestFailure() }
        return stored.values.filter { range.contains($0.day) }.sorted { $0.day < $1.day }
    }

    func save(_ log: CycleDayLog) async throws {
        if failsWrites { throw CycleTestFailure() }
        stored[log.day] = log
    }

    func deleteCycleLog(on day: CalendarDay) async throws {
        if failsWrites { throw CycleTestFailure() }
        stored[day] = nil
    }

    func deleteAllCycleLogs() async throws {
        if failsWrites { throw CycleTestFailure() }
        stored = [:]
    }
}

struct CycleProfileStore: ProfileRepository {
    var stored: AthleteProfile

    func profile() async throws -> AthleteProfile { stored }
    func save(_ profile: AthleteProfile) async throws {}
}

struct BrokenHealth: CycleSource {
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        throw CycleTestFailure()
    }
}

struct HealthPeriods: CycleSource {
    var events: [MenstrualEvent]

    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        events.filter { range.contains($0.day) }
    }
}

struct MissingHealth: CycleSource {
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        throw CycleSourceUnavailable()
    }
}

func cycleProfile(_ mode: CycleTrackingMode = .naturalCycle, birthYear: Int? = 1996) -> AthleteProfile {
    var profile = AthleteProfile()
    profile.cycleTracking = mode
    profile.birthYear = birthYear
    return profile
}
