import Domain
import Foundation
import Testing
import TrainingServices

private enum ScriptedFailure: Error { case failed }

private actor ScriptedCheckIns: CheckInRepository {
    let rangeResult: Result<[CheckIn], ScriptedFailure>
    let dayResult: Result<CheckIn?, ScriptedFailure>
    private(set) var dayCalls = 0

    init(range: Result<[CheckIn], ScriptedFailure>, day: Result<CheckIn?, ScriptedFailure> = .success(nil)) {
        rangeResult = range
        dayResult = day
    }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] { try rangeResult.get() }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? { dayCalls += 1; return try dayResult.get() }
    func save(_ checkIn: CheckIn) async throws {}
}

@Suite("Check-in availability")
struct CheckInAvailabilityTests {
    private let today = CalendarDay(year: 2026, month: 12, day: 23)

    private func load(_ source: (any CheckInRepository)?) async -> TrainingRecordLoader.Snapshot {
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: source, workouts: nil, exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: nil
        )
        return await loader.load(now: today.startDate(in: Calendar(identifier: .gregorian)), profile: nil,
                                 calendar: Calendar(identifier: .gregorian))
    }

    @Test func unconfiguredIsVoluntaryMissingInput() async {
        let result = await load(nil)
        #expect(result.currentCheckInAvailability == .unconfigured)
        #expect(result.checkIn == nil)
        #expect(!result.checkInHistoryFailed)
    }

    @Test func successfulCurrentRangeSkipsThrowingPointRead() async {
        let entry = CheckIn(day: today, isSick: true)
        let source = ScriptedCheckIns(range: .success([entry]), day: .failure(.failed))
        let result = await load(source)
        #expect(result.checkIn == entry)
        #expect(result.currentCheckInAvailability == .available)
        #expect(!result.checkInHistoryFailed)
        #expect(await source.dayCalls == 0)
    }

    @Test func recoveredSymptomsKeepRedReadiness() async {
        let calendar = Calendar(identifier: .gregorian)
        for entry in [CheckIn(day: today, isSick: true), CheckIn(day: today, exerciseWarningSigns: true)] {
            let source = ScriptedCheckIns(range: .failure(.failed), day: .success(entry))
            let result = await load(source)
            let readiness = result.assessment(
                profile: nil, now: today.startDate(in: calendar), calendar: calendar
            ).readiness
            #expect(readiness.level == .red)
            #expect(readiness.reasons.contains(entry.isSick ? .markedSick : .exerciseWarningSigns))
        }
    }

    @Test func rangeWithoutTodayIsAuthoritativeAndSkipsFallback() async {
        let oldDay = CalendarDay(year: 2026, month: 12, day: 22)
        let source = ScriptedCheckIns(range: .success([CheckIn(day: oldDay)]), day: .failure(.failed))
        let result = await load(source)
        #expect(result.allCheckIns.map(\.day) == [oldDay])
        #expect(result.currentCheckInAvailability == .available)
        #expect(result.checkIn == nil)
        #expect(await source.dayCalls == 0)
    }

    @Test func emptySuccessfulRangeIsAuthoritativeNil() async {
        let source = ScriptedCheckIns(range: .success([]))
        let result = await load(source)
        #expect(result.currentCheckInAvailability == .available)
        #expect(result.checkIn == nil)
        #expect(await source.dayCalls == 0)
    }

    @Test func rangeFailureRecoversKnownCurrentAndKeepsHistoryFailure() async {
        let entry = CheckIn(day: today, isSick: true)
        let source = ScriptedCheckIns(range: .failure(.failed), day: .success(entry))
        let result = await load(source)
        #expect(result.currentCheckInAvailability == .available)
        #expect(result.checkIn == entry)
        #expect(result.checkInHistoryFailed)
    }

    @Test func wrongDayFallbackIsRejected() async {
        let wrong = CheckIn(day: CalendarDay(year: 2026, month: 12, day: 22), isSick: true)
        let source = ScriptedCheckIns(range: .failure(.failed), day: .success(wrong))
        let result = await load(source)
        #expect(result.currentCheckInAvailability == .unavailable)
        #expect(result.checkIn == nil)
        #expect(result.checkInHistoryFailed)
    }

    @Test func fallbackNilIsAuthoritativeButTwoFailuresAreUnavailable() async {
        let recovered = ScriptedCheckIns(range: .failure(.failed), day: .success(nil))
        let first = await load(recovered)
        #expect(first.currentCheckInAvailability == .available)
        #expect(first.checkIn == nil)
        let failed = ScriptedCheckIns(range: .failure(.failed), day: .failure(.failed))
        let second = await load(failed)
        #expect(second.currentCheckInAvailability == .unavailable)
        #expect(second.checkIn == nil)
        #expect(second.checkInHistoryFailed)
    }
}
