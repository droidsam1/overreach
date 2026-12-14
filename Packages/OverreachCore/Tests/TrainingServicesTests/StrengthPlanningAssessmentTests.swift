import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Shared strength planning assessment")
struct StrengthPlanningAssessmentTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        value.firstWeekday = 2
        return value
    }()
    private let routine = Routine(name: "Upper")
    private let optional = Routine(name: "Mobility")

    private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
        CalendarDay(year: year, month: month, day: day)
    }

    private func session(for day: CalendarDay) -> StrengthSession {
        let start = day.startDate(in: calendar).addingTimeInterval(8 * 3_600)
        return StrengthSession(name: "Upper", startedAt: start, endedAt: start.addingTimeInterval(3_600),
                               routineID: routine.id)
    }

    private func rotationSession(_ name: String, daysAgo: Int, now: Date) -> StrengthSession {
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        return StrengthSession(
            name: name, startedAt: start, endedAt: start.addingTimeInterval(1_800),
            entries: [ExerciseEntry(exerciseID: UUID(), sets: [WorkoutSet(weightKg: 60, reps: 8)])]
        )
    }

    @Test func inferredRotationSharesCutoffAdjustmentsAndUnavailableBehavior() throws {
        let today = CalendarDay(year: 2026, month: 12, day: 14)
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let names = ["A", "B", "C", "D", "A", "C", "B", "D", "A", "B", "C", "D"]
        let sessions = names.enumerated().map { index, name in
            rotationSession(name, daysAgo: 119 - index * 2, now: now)
        } + [rotationSession("Old", daysAgo: 130, now: now)]
        let adjustment = RotationAdjustment(
            day: CalendarDay(sessions[5].startedAt, calendar: calendar),
            kind: .swap(from: "name:b", to: "name:c")
        )
        let record = TrainingRecord(
            sessions: sessions, exercises: [], settings: [:], routines: [], runs: []
        )

        let answer = try #require(StrengthPlanningAssessment.InferredRotation.next(
            in: record, adjustments: [adjustment], now: now, calendar: calendar
        ))
        #expect(answer.order.map { $0.name } == ["A", "B", "C", "D"])
        #expect(answer.next.name == "A")
        #expect(StrengthPlanningAssessment.InferredRotation.next(
            in: record, adjustments: [adjustment], now: now, sessionsAvailable: false, calendar: calendar
        ) == nil)
        #expect(StrengthPlanningAssessment.InferredRotation.next(
            sessions: [rotationSession("A", daysAgo: 121, now: now)], adjustments: [], now: now,
            calendar: calendar
        ) == nil)
    }

    @Test func midweekBlockRolloverKeepsCalendarAdherenceAndBlockRotationDistinct() throws {
        // The block week starts Wednesday 30 Dec; the calendar week starts Monday 4 Jan.
        let blockStart = day(2026, 12, 30)
        let today = day(2027, 1, 4)
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let block = TrainingBlock(
            focus: .strength, start: blockStart, plannedWeeks: 4, isDeclared: true,
            routineIDs: [routine.id], sessionsPerWeek: 2
        )
        let completed = [session(for: day(2026, 12, 30)), session(for: day(2027, 1, 1))]
        let calendarAnswer = StrengthPlanningAssessment.calendar(
            .init(sessions: completed, currentBlock: block), now: now, calendar: calendar
        )
        let blockAnswer = StrengthPlanningAssessment.block(
            in: block, routines: [routine, optional], targetSessions: completed,
            rotationSessions: completed, now: now, calendar: calendar
        )
        let progress = try #require(calendarAnswer.progress)
        #expect(progress.strengthPlanned == 2 && progress.strengthDone == 0)
        #expect(calendarAnswer.strength.remaining == 2)
        #expect(calendarAnswer.strength.undatedRequiredRemaining == 2)
        #expect(calendarAnswer.strength.targetMet == false)
        #expect(blockAnswer.targetMet)
        #expect(blockAnswer.pending == nil)
    }

    @Test func datedAndOptionalStrengthKeepTheirCalendarRules() throws {
        let today = day(2026, 11, 18)
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let block = TrainingBlock(focus: .strength, start: day(2026, 11, 9), isDeclared: true,
                                  routineIDs: [routine.id], sessionsPerWeek: 2,
                                  optionalRoutineIDs: [optional.id])
        let dated = PlannedStrength(day: day(2026, 11, 17), routineID: routine.id)
        let extra = PlannedStrength(day: today, routineID: optional.id)
        let progress = try #require(StrengthPlanningAssessment.calendar(
            .init(strength: [dated, extra], sessions: [session(for: dated.day)], currentBlock: block),
            now: now, calendar: calendar
        ).progress)
        #expect(progress.strengthPlanned == 1)
        #expect(progress.strengthDone == 1)
    }

    @Test func unavailableSessionReadKeepsCalendarContextButSuppressesStrengthAnswers() throws {
        let today = day(2026, 11, 18)
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let block = TrainingBlock(focus: .strength, start: day(2026, 11, 9), isDeclared: true,
                                  routineIDs: [routine.id])
        let calendarAnswer = StrengthPlanningAssessment.calendar(
            .init(strength: [PlannedStrength(day: today, routineID: routine.id)], currentBlock: block),
            now: now, sessionsAvailable: false, calendar: calendar
        )
        let blockAnswer = StrengthPlanningAssessment.block(
            in: block, routines: [routine], targetSessions: [], rotationSessions: [], now: now,
            sessionsAvailable: false, calendar: calendar
        )
        #expect(calendarAnswer.progress?.strengthPlanned == 1)
        #expect(calendarAnswer.strength.done == nil)
        #expect(!blockAnswer.targetMet)
        #expect(blockAnswer.pending == nil)
    }
}
