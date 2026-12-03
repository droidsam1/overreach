import Analytics
import Domain
import Foundation
import Testing

/// Flexible undated strength rotations next to a plan's other work: optional sessions, rest weeks and sessions done
/// on other weekdays than a dated schedule (ADR-0054).
@Suite("Undated rotation coordination")
struct HybridRotationCoordinationTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private let upper = Routine(name: "Upper")
    private let lower = Routine(name: "Lower")
    private let mobility = Routine(name: "Mobility")
    private let start = CalendarDay(year: 2027, month: 1, day: 4)  // a Monday

    private func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar) }

    /// Two required lifts a week, a third allowed, and an optional mobility routine outside the rotation.
    private func block(perWeek: Int = 2, maximum: Int? = 3) -> TrainingBlock {
        TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 4, isDeclared: true, name: "Base",
            routineIDs: [upper.id, lower.id], sessionsPerWeek: perWeek, maxSessionsPerWeek: maximum,
            optionalRoutineIDs: [mobility.id]
        )
    }

    private func session(on offset: Int, _ routine: Routine) -> StrengthSession {
        StrengthSession(
            name: routine.name, startedAt: day(offset).startDate(in: calendar).addingTimeInterval(18 * 3_600),
            routineID: routine.id
        )
    }

    private func next(_ block: TrainingBlock, _ sessions: [StrengthSession], today offset: Int) -> PlannedSession? {
        PlanSchedule.next(
            blocks: [block], routines: [upper, lower, mobility], sessions: sessions, today: day(offset),
            calendar: calendar
        )
    }

    @Test func theThirdLiftIsOfferedButNeverCountedAsMissed() throws {
        let twoDone = [session(on: 0, upper), session(on: 2, lower)]
        // Offered: two done, the block allows three.
        #expect(next(block(), twoDone, today: 3)?.routine == upper)
        // Not offered once three are done.
        #expect(next(block(), twoDone + [session(on: 3, upper)], today: 4) == nil)

        // Two required lifts in each finished week and no third one: nothing is missed.
        let weeks = twoDone + [session(on: 7, upper), session(on: 9, lower)]
        let review = try #require(PlanReviewer.review(blocks: [block()], sessions: weeks, today: day(14),
                                                      calendar: calendar))
        #expect(review.weeks.map(\.planned) == [2, 2, 2])
        #expect(review.weeks.map(\.done) == [2, 2, 0])
        #expect(review.adjustments.isEmpty)
    }

    @Test func anOptionalRoutineIsOutsideTheRotationAndTheCount() throws {
        let sessions = [session(on: 0, upper), session(on: 1, mobility), session(on: 2, mobility)]
        // The mobility sessions neither advance the rotation nor use up the week.
        #expect(next(block(maximum: 2), sessions, today: 3)?.routine == lower)
        let review = try #require(PlanReviewer.review(blocks: [block()], sessions: sessions, today: day(3),
                                                      calendar: calendar))
        #expect(review.currentWeek?.done == 1)
    }

    @Test func aTravelWeekOffersNoStrengthAndMissesNothing() throws {
        let travel = block(perWeek: 0, maximum: nil)
        #expect(travel.isStrengthRest)
        #expect(next(travel, [], today: 2) == nil)
        let review = try #require(PlanReviewer.review(blocks: [travel], sessions: [], today: day(21),
                                                      calendar: calendar))
        #expect(review.weeks.map(\.planned) == [0, 0, 0, 0])
        #expect(review.adjustments.isEmpty)
    }

    @Test func theRotationFollowsTheSessionsReallyDoneNotTheDaysOfADatedSchedule() throws {
        // A dated plan would have said upper on Monday and lower on Wednesday. The athlete lifted lower on
        // Tuesday and upper on Friday instead.
        let actual = [session(on: 1, lower), session(on: 4, upper)]
        #expect(next(block(maximum: 2), actual, today: 5) == nil)  // two done this week: the cap counts them
        let monday = try #require(next(block(maximum: 2), actual, today: 7))
        #expect(monday.routine == lower)
        #expect(monday.week == 2)
        // One session only: the next one is the other routine, on any day.
        #expect(next(block(), [actual[0]], today: 3)?.routine == upper)
    }
}
