import Domain
import Foundation
import Testing
import TrainingServices

/// Optional work, weekly ranges and rest blocks in the week's progress (ADR-0054).
@Suite("Week progress with optional work")
struct WeekProgressPlanTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()
    private let upper = UUID()
    private let mobility = UUID()

    /// Wednesday 18 November 2026 at noon: the week runs from Monday 16 to Sunday 22.
    private var now: Date { day(18).startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func day(_ number: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: 11, day: number)
    }

    private func session(_ routine: UUID, on number: Int) -> StrengthSession {
        let start = day(number).startDate(in: calendar).addingTimeInterval(8 * 3_600)
        return StrengthSession(name: "Gym", startedAt: start, endedAt: start.addingTimeInterval(3_600),
                               routineID: routine)
    }

    private func block(perWeek: Int, minimum: Int? = nil) -> TrainingBlock {
        TrainingBlock(focus: .strength, start: day(9), plannedWeeks: 4, isDeclared: true, routineIDs: [upper],
                      sessionsPerWeek: perWeek, minSessionsPerWeek: minimum, optionalRoutineIDs: [mobility])
    }

    @Test func optionalRunsAreNeitherPlannedNorMissed() throws {
        let required = PlannedRun(day: day(17), purpose: .easy, durationMinutes: 20)
        let optional = PlannedRun(day: day(20), purpose: .easy, durationMinutes: 20, isOptional: true)
        let week = try #require(WeekProgress.make(.init(runs: [required, optional]), now: now, calendar: calendar))
        #expect(week.runsPlanned == 1)
        #expect(week.sessionsPlanned == 1)
        // The day still shows the optional run.
        #expect(week.days.first { $0.day == day(20) }?.plannedOptionalRun == true)
        #expect(week.days.first { $0.day == day(20) }?.state == .plannedOptionalRun)
    }

    @Test func theBlockMinimumIsTheWeeklyTargetAndExtrasDoNotCount() throws {
        let inputs = WeekProgress.Inputs(
            sessions: [session(upper, on: 16), session(mobility, on: 17)], currentBlock: block(perWeek: 3, minimum: 2)
        )
        let week = try #require(WeekProgress.make(inputs, now: now, calendar: calendar))
        #expect(week.sessionsPlanned == 2)
        #expect(week.sessionsDone == 1)
    }

    @Test func aRestBlockPlansNoStrength() throws {
        let inputs = WeekProgress.Inputs(currentBlock: block(perWeek: 0))
        let week = try #require(WeekProgress.make(inputs, now: now, calendar: calendar))
        #expect(week.sessionsPlanned == 0)
    }

    @Test func blocksAndRunsSavedBeforeTheNewFieldsStillDecode() throws {
        let blockJSON = #"{"focus":"strength","start":{"year":2026,"month":11,"day":9},"isDeclared":true}"#
        let decoded = try JSONDecoder().decode(TrainingBlock.self, from: Data(blockJSON.utf8))
        #expect(decoded.optionalRoutineIDs.isEmpty && decoded.weekAdjustments.isEmpty)
        #expect(decoded.requiredSessionsPerWeek == 1)

        var plan = block(perWeek: 3, minimum: 2)
        plan.weekAdjustments = [.init(week: 2, setsMultiplier: 0.5)]
        let roundTrip = try JSONDecoder().decode(TrainingBlock.self, from: JSONEncoder().encode(plan))
        #expect(roundTrip == plan)

        let structured = PlannedRun(
            day: day(17), purpose: .intervals, durationMinutes: 30,
            prescription: .init(repetitions: 6, recoverySeconds: 60, intensityBasis: nil, intensityTarget: nil,
                                structure: .init(warmUpMinutes: 5, workSeconds: 120, recovery: .walk)),
            isOptional: true
        )
        let run = try JSONDecoder().decode(PlannedRun.self, from: JSONEncoder().encode(structured))
        #expect(run == structured)
        #expect(run.prescription?.structure?.recovery == .walk)
    }

    // MARK: Undated rotation next to planned runs (hybrid)

    @Test func anUndatedRotationCountsByTheBlockTargetNextToTheRequiredRunsOnly() throws {
        let required = PlannedRun(day: day(17), purpose: .easy, durationMinutes: 20)
        let optional = PlannedRun(day: day(20), purpose: .long, distanceMeters: 3_000, isOptional: true)
        let inputs = WeekProgress.Inputs(
            runs: [required, optional], sessions: [session(upper, on: 16), session(mobility, on: 17)],
            currentBlock: block(perWeek: 3, minimum: 2)
        )
        let week = try #require(WeekProgress.make(inputs, now: now, calendar: calendar))
        // Two required lifts and one required run; the third lift, the mobility session and the long run are extras.
        #expect(week.sessionsPlanned == 3)
        #expect(week.sessionsDone == 1)
        #expect(week.strengthPlanned == 2 && week.strengthDone == 1)
        #expect(week.runsPlanned == 1 && week.runsDone == 0)
    }

    @Test func aTravelWeekWithNoStrengthAndNoRunsPlansNothingAndMissesNothing() throws {
        let inputs = WeekProgress.Inputs(currentBlock: block(perWeek: 0))
        let week = try #require(WeekProgress.make(inputs, now: now, calendar: calendar))
        #expect(week.sessionsPlanned == 0 && week.sessionsDone == 0)
        #expect(week.days.filter { $0.day < day(18) }.allSatisfy { $0.displayState == .restImplied })
    }

    @Test func aRestBlockStillShowsItsOwnRunsAsTheOnlyPlannedSessions() throws {
        let run = PlannedRun(day: day(19), purpose: .easy, durationMinutes: 20)
        let week = try #require(WeekProgress.make(
            .init(runs: [run], currentBlock: block(perWeek: 0)), now: now, calendar: calendar
        ))
        #expect(week.sessionsPlanned == 1)
        #expect(week.strengthPlanned == 0)
    }
}
