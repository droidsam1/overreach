@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Power, maximal strength and size beside a run")
struct ConcurrentFatiguePairingTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    /// Wednesday 9 December 2026.
    private let today = CalendarDay(year: 2026, month: 12, day: 9)

    private func exercise(_ name: String) throws -> Exercise {
        try #require(ExerciseCatalog.builtIn.first { $0.name == name })
    }

    private func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }

    private func at(_ hour: Double, day offset: Int = 0) -> Date {
        day(offset).startDate(in: calendar).addingTimeInterval(hour * 3_600)
    }

    private func goal(_ kind: TrainingGoal.Kind, lifts: [Exercise] = []) -> TrainingGoal {
        TrainingGoal(kind: kind, priorityLifts: lifts.map(\.id))
    }

    /// The boundary fixture: the same hard run at 07:00 and a lift that starts `gap` hours after it ends.
    private func pairing(
        _ exercise: Exercise, goal: TrainingGoal?, sets: Int = 3, reps: Int = 10, weight: Double = 50,
        gap: Double? = 1, constraint: ConcurrentFatigue.Constraint? = nil
    ) -> ConcurrentFatigue.Pairing {
        let session = StrengthSession(name: "Legs", startedAt: at(9 + (gap ?? 0)), entries: [ExerciseEntry(
            exerciseID: exercise.id, sets: (0..<sets).map { _ in WorkoutSet(weightKg: weight, reps: reps, rpe: 8) }
        )])
        let legs = ConcurrentFatigue.legDemand(
            of: session, lowerBody: ConcurrentFatigue.lowerBodyExercises([exercise])
        )
        let run = ConcurrentFatigue.Session(
            day: today, kind: .run(hard: true), start: gap.map { _ in at(7) }, end: gap.map { _ in at(8) }
        )
        let lift = ConcurrentFatigue.Session(
            day: today, kind: .strength(legs: legs), start: gap.map { at(8 + $0) }
        )
        return ConcurrentFatigue.pairing(
            run: run, lift: lift,
            qualities: ConcurrentFatigue.lowerBodyQualities(of: [exercise.id], exercises: [exercise], goal: goal),
            constraint: constraint, calendar: calendar
        )
    }

    private func longTerm(
        _ quality: ConcurrentFatigue.TrainingQuality, _ outlook: ConcurrentFatigue.Outlook
    ) -> ConcurrentFatigue.LongTerm {
        .init(quality: quality, outlook: outlook, evidence: ConcurrentFatigue.qualityEvidence)
    }

    @Test func theSameHardRunBesideFourKindsOfWork() throws {
        let jump = try exercise("Box Jump")
        let squat = try exercise("Squat (Barbell)")
        let bench = try exercise("Bench Press (Barbell)")
        let power = pairing(jump, goal: nil, reps: 3, weight: 0)
        let strength = pairing(squat, goal: goal(.strength, lifts: [squat]), reps: 3, weight: 140)
        let size = pairing(squat, goal: goal(.hypertrophy))
        let upper = pairing(bench, goal: goal(.strength, lifts: [bench]), reps: 3, weight: 100)

        #expect(power.longTerm == [longTerm(.power, .mayBlunt)])
        #expect(strength.longTerm == [longTerm(.maximalStrength, .mayBlunt)])
        #expect(size.longTerm == [longTerm(.size, .notShown)])
        #expect(upper.longTerm.isEmpty)
        #expect(upper.acute == .compatible)
        // Acute fatigue is the same for every leg session on one day; only the long-term part tells them apart.
        for leg in [power, strength, size] {
            #expect(leg.acute.verdict == .caution)
            #expect(leg.acute.reasons == [.sameDay(runFirst: true, gapHours: 1), .shortGap(hours: 1)])
        }
    }

    @Test func threeHoursApartIsTheBoundary() throws {
        let jump = try exercise("Box Jump")
        #expect(pairing(jump, goal: nil, gap: 2.9).longTerm == [longTerm(.power, .mayBlunt)])
        #expect(pairing(jump, goal: nil, gap: 3).longTerm == [longTerm(.power, .notShown)])
    }

    @Test func unknownOrderStaysUnknown() throws {
        let squat = try exercise("Squat (Barbell)")
        let answer = pairing(squat, goal: goal(.strength, lifts: [squat]), gap: nil)
        #expect(answer.acute.reasons == [.sameDay(runFirst: nil, gapHours: nil)])
        #expect(answer.longTerm == [longTerm(.maximalStrength, .timingUnknown)])
    }

    @Test func aFirstSessionWithoutAnEndTimeLeavesTheGapUnknown() {
        let answer = ConcurrentFatigue.pairing(
            run: .init(day: today, kind: .run(hard: true), start: at(12)),
            lift: .init(day: today, kind: .strength(legs: .heavy), start: at(7)),
            qualities: [.power], calendar: calendar
        )
        #expect(answer.longTerm == [longTerm(.power, .timingUnknown)])
    }

    @Test func acrossDaysOnlyAcuteFatigueApplies() throws {
        let squat = try exercise("Squat (Barbell)")
        let answer = ConcurrentFatigue.pairing(
            run: .init(day: day(1), kind: .run(hard: true)), lift: .init(day: today, kind: .strength(legs: .heavy)),
            qualities: [.maximalStrength], calendar: calendar
        )
        #expect(answer.acute.reasons == [.hardRunAfterHeavyLegs(today)])
        #expect(answer.longTerm.isEmpty)
        #expect(ConcurrentFatigue.lowerBodyQualities(of: [squat.id], exercises: [squat], goal: nil).isEmpty)
    }

    @Test func anExplicitConstraintWins() throws {
        let jump = try exercise("Box Jump")
        for constraint in [ConcurrentFatigue.Constraint.race, .pain, .illness] {
            let answer = pairing(jump, goal: nil, constraint: constraint)
            #expect(answer.constraint == constraint)
            #expect(answer.longTerm.isEmpty)
            #expect(answer.acute.verdict == .caution)
        }
    }

    @Test func unknownGoalsAndProgressionStayAsBefore() throws {
        let squat = try exercise("Squat (Barbell)")
        for goal in [nil, goal(.general), goal(.hybrid)] {
            #expect(ExerciseProgressionDefaults.qualities(of: squat, goal: goal).isEmpty)
        }
        let custom = Exercise(name: "Sled", primaryMuscles: [.quadriceps], isCustom: true)
        #expect(ExerciseProgressionDefaults.qualities(of: custom, goal: goal(.hypertrophy)).isEmpty)
        #expect(ExerciseProgressionDefaults.scheme(for: squat, focus: nil) ==
                .doubleProgression(sets: 3, minReps: 6, maxReps: 12, targetRPE: 8))
    }

    // MARK: Week re-plan

    private func pairings(
        goal: TrainingGoal, runs: [PlannedRun], routine: Routine, exercises: [Exercise]
    ) throws -> [WeekReplanner.PlannedPairing] {
        var goal = goal
        // A missed interval session gives the planner a proposal to carry the pairings.
        goal.setRunningSchedule([PlannedRun(day: day(-1), purpose: .intervals, durationMinutes: 45)] + runs)
        goal.setStrengthSchedule([PlannedStrength(day: day(1), routineID: routine.id)])
        let inputs = WeekReplanner.Inputs(goal: goal, routines: [routine], exercises: exercises)
        return try #require(WeekReplanner.assessment(inputs, today: today, calendar: calendar)).pairings
    }

    @Test func aProposedWeekKeepsPlannedOrderUnknownAndLetsARaceWin() throws {
        let jump = try exercise("Box Jump")
        let routine = Routine(name: "Jumps", exerciseIDs: [jump.id])
        let tempo = PlannedRun(day: day(1), purpose: .tempo, durationMinutes: 40)
        let plain = try pairings(goal: goal(.hybrid), runs: [tempo], routine: routine, exercises: [jump])
        let found = try #require(plain.first { $0.runID == tempo.id })
        #expect(found.pairing.longTerm == [longTerm(.power, .timingUnknown)])
        #expect(found.pairing.constraint == nil)

        let race = PlannedRun(day: day(2), purpose: .race, durationMinutes: 40)
        let raceWeek = try pairings(goal: goal(.hybrid), runs: [tempo, race], routine: routine, exercises: [jump])
        let beforeRace = try #require(raceWeek.first { $0.runID == tempo.id })
        #expect(beforeRace.pairing.constraint == .race)
        #expect(beforeRace.pairing.longTerm.isEmpty)
    }

    @Test func restDaysAndSessionsAlreadyDoneTodayAreNotPairs() throws {
        let jump = try exercise("Box Jump")
        let routine = Routine(name: "Jumps", exerciseIDs: [jump.id])
        let run = PlannedRun(day: today, purpose: .tempo, durationMinutes: 40)
        var planned = goal(.hybrid)
        planned.setRunningSchedule([run])

        func found(
            _ strength: PlannedStrength, sessions: [StrengthSession] = [], recorded: [RunActivity] = []
        ) -> Int {
            var goal = planned
            goal.setStrengthSchedule([strength])
            let inputs = WeekReplanner.Inputs(
                goal: goal, sessions: sessions, recordedRuns: recorded, routines: [routine], exercises: [jump]
            )
            return WeekReplanPlan(goal: goal, inputs: inputs, today: today, calendar: calendar, settings: .init())
                .plannedPairings().count
        }

        let lift = PlannedStrength(day: today, routineID: routine.id)
        #expect(found(lift) == 1)
        #expect(found(PlannedStrength(day: today, routineID: nil)) == 0)
        let done = StrengthSession(name: "Jumps", startedAt: at(7), endedAt: at(8), routineID: routine.id)
        #expect(found(lift, sessions: [done]) == 0)
        let unlinked = RunActivity(
            id: "r", source: .garmin, startedAt: at(7), durationSeconds: 1_800, distanceMeters: 5_000
        )
        #expect(found(lift, recorded: [unlinked]) == 0)
    }

    @Test func recentPainAndIllnessWinInAProposedWeek() throws {
        var report = RunPainReport(
            activityID: "r", source: .garmin, startedAt: at(7, day: -2), durationSeconds: 1_800
        )
        report.answer(during: 6, after: 6, settledByMorning: false)
        var painful = goal(.hybrid)
        painful.record(report)
        let plan = WeekReplanPlan(
            goal: painful, inputs: .init(goal: painful), today: today, calendar: calendar, settings: .init()
        )
        #expect(plan.constraint(on: today) == .pain)
        let sick = WeekReplanPlan(
            goal: painful, inputs: .init(goal: painful, sickDays: [day(-2)]), today: today, calendar: calendar,
            settings: .init()
        )
        #expect(sick.constraint(on: today) == .illness)
        // Sick and sore two days ago: covered up to a week after, not the weeks beyond.
        #expect(sick.constraint(on: day(5)) == .illness)
        #expect(sick.constraint(on: day(6)) == nil)
        #expect(plan.constraint(on: day(6)) == nil)
    }
}
