import Domain
import Foundation
import Testing

@testable import Analytics

/// Replay fixtures for the residual-fatigue model (#507, ADR-0058): recorded sessions in the shape the app stores
/// them, and the answer the model gives for the next one.
@Suite("Concurrent fatigue replay")
struct ConcurrentFatigueReplayTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private let monday = CalendarDay(year: 2026, month: 11, day: 16)

    private func at(_ day: CalendarDay, hour: Double) -> Date {
        day.startDate(in: calendar).addingTimeInterval(hour * 3_600)
    }

    private func lift(
        _ exercise: Exercise, on day: CalendarDay, hour: Double = 8, sets: Int, reps: Int = 5, rpe: Double? = 8
    ) -> ConcurrentFatigue.Session {
        let start = at(day, hour: hour)
        let session = StrengthSession(
            name: exercise.name, startedAt: start, endedAt: start.addingTimeInterval(3_600),
            entries: [ExerciseEntry(
                exerciseID: exercise.id,
                sets: Array(repeating: WorkoutSet(weightKg: 100, reps: reps, rpe: rpe), count: sets)
            )]
        )
        let lower = ConcurrentFatigue.lowerBodyExercises([squat, bench])
        return ConcurrentFatigue.session(session, lowerBody: lower, calendar: calendar)
    }

    private func run(on day: CalendarDay, hour: Double, minutes: Double, hard: Bool) -> ConcurrentFatigue.Session {
        let start = at(day, hour: hour)
        return ConcurrentFatigue.Session(
            day: day, kind: .run(hard: hard), start: start, end: start.addingTimeInterval(minutes * 60)
        )
    }

    private func answer(
        _ candidate: ConcurrentFatigue.Session, _ others: [ConcurrentFatigue.Session]
    ) -> ConcurrentFatigue.Answer {
        ConcurrentFatigue.compatibility(of: candidate, with: others, calendar: calendar)
    }

    @Test func intervalsTheDayAfterHeavySquatsConflict() {
        let squats = lift(squat, on: monday, sets: 8)
        #expect(squats.kind == .strength(legs: .heavy))
        let tuesday = monday.adding(days: 1, calendar: calendar)
        let result = answer(run(on: tuesday, hour: 18, minutes: 45, hard: true), [squats])
        #expect(result.verdict == .conflict)
        #expect(result.reasons == [.hardRunAfterHeavyLegs(monday)])
        #expect(result.evidence == ConcurrentFatigue.evidence)
        // Two days later the legs have had 48 h.
        let wednesday = monday.adding(days: 2, calendar: calendar)
        #expect(answer(run(on: wednesday, hour: 18, minutes: 45, hard: true), [squats]).verdict == .compatible)
    }

    @Test func easyRunAfterAnUpperBodyDayIsCompatible() {
        let upper = lift(bench, on: monday, sets: 12, rpe: 10)
        #expect(upper.kind == .strength(legs: .none))
        let tuesday = monday.adding(days: 1, calendar: calendar)
        #expect(answer(run(on: tuesday, hour: 7, minutes: 30, hard: false), [upper]) == .compatible)
        // Even on the same day, upper-body work leaves running alone.
        #expect(answer(run(on: monday, hour: 9, minutes: 30, hard: true), [upper]) == .compatible)
    }

    @Test func longHillyRunBeforeLegDayIsACaution() {
        let saturday = monday.adding(days: 5, calendar: calendar)
        let sunday = saturday.adding(days: 1, calendar: calendar)
        let start = at(saturday, hour: 8)
        let hilly = RunActivity(
            id: "hilly", source: .garmin, startedAt: start, durationSeconds: 95 * 60, distanceMeters: 16_000,
            elevationGainMeters: 420, elevationLossMeters: 420
        )
        let carryover = RunCarryover.assessment(run: hilly, recentRuns: [], checkIn: nil, nextSessionStart: nil)
        #expect(carryover.reasons.contains(.long) && carryover.reasons.contains(.hilly))
        let recorded = ConcurrentFatigue.session(hilly, carryover: carryover, calendar: calendar)
        let legDay = lift(squat, on: sunday, sets: 8)
        let result = answer(legDay, [recorded])
        #expect(result.verdict == .caution)
        #expect(result.reasons == [.heavyLegsAfterHardRun(saturday)])
    }

    @Test func habituatedRunnerAndNoviceGetDifferentAnswers() {
        let wednesday = monday.adding(days: 2, calendar: calendar)
        let thursday = wednesday.adding(days: 1, calendar: calendar)
        let start = at(wednesday, hour: 18)
        let run = RunActivity(id: "run", source: .garmin, startedAt: start, durationSeconds: 40 * 60,
                              distanceMeters: 7_000)
        let covered = start.addingTimeInterval(-30 * 86_400)
        let habit = (1...6).map { index in
            RunActivity(id: "prior-\(index)", source: .garmin,
                        startedAt: start.addingTimeInterval(-Double(index) * 2 * 86_400),
                        durationSeconds: 40 * 60, distanceMeters: 7_000)
        }
        let habituated = RunCarryover.assessment(run: run, recentRuns: habit, checkIn: nil, nextSessionStart: nil,
                                                 historyCoveredSince: covered)
        let novice = RunCarryover.assessment(run: run, recentRuns: [], checkIn: nil, nextSessionStart: nil,
                                             historyCoveredSince: covered)
        #expect(habituated.level == .light)
        #expect(novice.reasons == [.unaccustomed])

        let legDay = lift(squat, on: thursday, sets: 8)
        let forHabituated = answer(legDay, [ConcurrentFatigue.session(run, carryover: habituated, calendar: calendar)])
        let forNovice = answer(legDay, [ConcurrentFatigue.session(run, carryover: novice, calendar: calendar)])
        #expect(forHabituated == .compatible)
        #expect(forNovice.verdict == .caution)
        #expect(forNovice.reasons == [.heavyLegsAfterHardRun(wednesday)])
    }

    @Test func sameDayDoubleInBothOrders() throws {
        // Strength in the morning, intervals in the evening: same day, a long gap.
        let liftFirst = lift(squat, on: monday, hour: 8, sets: 8)
        let evening = run(on: monday, hour: 18, minutes: 45, hard: true)
        let apart = answer(evening, [liftFirst])
        #expect(apart.verdict == .caution)
        #expect(apart.reasons == [.sameDay(runFirst: false, gapHours: 9)])

        // Intervals first, then legs 30 minutes after: a short gap as well.
        let tuesday = monday.adding(days: 1, calendar: calendar)
        let morning = run(on: tuesday, hour: 7, minutes: 60, hard: true)
        let liftAfter = lift(squat, on: tuesday, hour: 8.5, sets: 8)
        let close = answer(liftAfter, [morning])
        #expect(close.verdict == .caution)
        let gap = try #require(close.reasons.compactMap { reason -> Double? in
            if case let .shortGap(hours) = reason { hours } else { nil }
        }.first)
        #expect(abs(gap - 0.5) < 0.001)
        #expect(close.reasons.contains(.sameDay(runFirst: true, gapHours: 0.5)))
    }

    @Test func heavyLegSessionsStayTwoDaysApart() {
        let first = lift(squat, on: monday, sets: 8)
        let tuesday = monday.adding(days: 1, calendar: calendar)
        #expect(answer(lift(squat, on: tuesday, sets: 8), [first]).reasons == [.heavyLegsTooClose(monday)])
        let wednesday = monday.adding(days: 2, calendar: calendar)
        #expect(answer(lift(squat, on: wednesday, sets: 8), [first]) == .compatible)
    }

    @Test func lowRepLoadsCountAsHeavy() {
        #expect(lift(squat, on: monday, sets: 3, reps: 3, rpe: nil).kind == .strength(legs: .heavy))
        #expect(lift(squat, on: monday, sets: 3, reps: 3, rpe: 7).kind == .strength(legs: .heavy))
        #expect(lift(squat, on: monday, sets: 3, reps: 10, rpe: 7).kind == .strength(legs: .moderate))
    }

    @Test func aCandidateWarnsAboutTheSessionItWouldCompromise() {
        let tuesday = monday.adding(days: 1, calendar: calendar)
        let plannedIntervals = run(on: tuesday, hour: 18, minutes: 45, hard: true)
        let result = answer(lift(squat, on: monday, sets: 8), [plannedIntervals])
        #expect(result.verdict == .conflict)
        #expect(result.reasons == [.hardRunAfterHeavyLegs(monday)])
    }
}
