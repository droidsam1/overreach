@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Re-planning the rest of the week")
struct WeekReplanTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    /// Wednesday 9 December 2026.
    private let today = CalendarDay(year: 2026, month: 12, day: 9)
    private let legs = UUID()
    private let upper = UUID()

    private func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }

    private func run(
        _ offset: Int, _ purpose: PlannedRun.Purpose, minutes: Int = 45, optional: Bool = false,
        done: Bool = false
    ) -> PlannedRun {
        let entry = PlannedRun(day: day(offset), purpose: purpose, durationMinutes: minutes, isOptional: optional)
        guard done else { return entry }
        return entry.updatingCompletion(PlannedRunCompletion(recording(offset, minutes: minutes)))
    }

    private func recording(_ offset: Int, minutes: Int = 45) -> RunActivity {
        RunActivity(
            id: "run-\(offset)", source: .garmin,
            startedAt: day(offset).startDate(in: calendar).addingTimeInterval(7 * 3_600),
            durationSeconds: Double(minutes * 60), distanceMeters: Double(minutes) * 170
        )
    }

    private func goal(
        runs: [PlannedRun], strength: [PlannedStrength] = [], priority: DisciplinePriority = .balanced
    ) -> TrainingGoal {
        var goal = TrainingGoal(kind: .hybrid, priority: priority)
        goal.setRunningSchedule(runs)
        goal.setStrengthSchedule(strength)
        return goal
    }

    private func propose(_ inputs: WeekReplanner.Inputs) -> WeekReplanner.Proposal? {
        WeekReplanner.propose(inputs, today: today, calendar: calendar)
    }

    // MARK: Fixtures from #506

    @Test func aMissedKeyIntervalSessionMovesAndTakesAnEasyRunsDay() throws {
        let intervals = run(-1, .intervals)
        let easy = run(1, .easy, minutes: 30)
        let long = run(3, .long, minutes: 90)
        let proposal = try #require(propose(.init(goal: goal(runs: [intervals, easy, long]),
                                                     unavailableDays: [day(5), day(6)])))
        #expect(proposal.changes == [
            .postponeRun(id: easy.id, day: day(1)),
            .moveRun(id: intervals.id, from: day(-1), target: day(1)),
        ])
        #expect(proposal.reasons[.moveRun(id: intervals.id, from: day(-1), target: day(1))] == .missedKeySession)
        #expect(proposal.triggers == [.missedRun(id: intervals.id, day: day(-1))])
        let moved = try #require(proposal.runs.first { $0.id == intervals.id })
        #expect(moved.day == day(1))
        #expect(moved.originalDay == day(-1))
        #expect(moved.purpose == .intervals)
        #expect(proposal.runs.first { $0.id == easy.id }?.isPostponed == true)
        #expect(proposal.runs.first { $0.id == long.id } == long)
    }

    @Test func threeAmberDaysMoveTodaysKeyRunToAFresherDay() throws {
        let tempo = run(0, .tempo)
        let long = run(4, .long, minutes: 90)
        let readiness: [CalendarDay: ReadinessLevel] = [day(-2): .amber, day(-1): .amber, day(0): .amber]
        let proposal = try #require(propose(.init(goal: goal(runs: [tempo, long]), readiness: readiness)))
        #expect(proposal.triggers == [.lowReadiness(days: 3)])
        #expect(proposal.changes == [.moveRun(id: tempo.id, from: day(0), target: day(2))])
        #expect(proposal.reasons[proposal.changes[0]] == .lowReadiness(days: 3))
    }

    @Test func lowReadinessEasesARunThatIsNotKey() throws {
        let tempo = run(1, .tempo)
        let readiness: [CalendarDay: ReadinessLevel] = [day(-3): .red, day(-2): .amber, day(-1): .amber]
        let proposal = try #require(propose(.init(
            goal: goal(runs: [tempo], priority: .strength), readiness: readiness
        )))
        #expect(proposal.changes == [.easeRun(id: tempo.id, day: day(1), from: .tempo, minutes: 30)])
        let eased = try #require(proposal.runs.first)
        #expect(eased.purpose == .easy)
        #expect(eased.durationMinutes == 30)
        #expect(eased.id == tempo.id)
    }

    @Test func twoLowDaysOrUnknownDaysDoNotTrigger() {
        let tempo = run(0, .tempo)
        let readiness: [CalendarDay: ReadinessLevel] = [day(-3): .amber, day(-2): .unknown, day(-1): .amber,
                                                        day(0): .amber]
        #expect(propose(.init(goal: goal(runs: [tempo]), readiness: readiness)) == nil)
    }

    @Test func afterTwoSickDaysNothingIsMadeUpAndTheNextQualityRunIsEased() throws {
        let missedEasy = run(-2, .easy)
        let missedIntervals = run(-1, .intervals)
        let tempo = run(1, .tempo)
        let long = run(3, .long, minutes: 90)
        let inputs = WeekReplanner.Inputs(
            goal: goal(runs: [missedEasy, missedIntervals, tempo, long]), sickDays: [day(-2), day(-1)]
        )
        let proposal = try #require(propose(inputs))
        #expect(proposal.triggers.first == .illnessEnded(lastSickDay: day(-1)))
        #expect(proposal.changes == [.easeRun(id: tempo.id, day: day(1), from: .tempo, minutes: 30)])
        #expect(proposal.notMadeUp == [
            .notMadeUp(id: missedEasy.id, day: day(-2), because: .illness),
            .notMadeUp(id: missedIntervals.id, day: day(-1), because: .illness),
        ])
        #expect(proposal.runs.first { $0.id == long.id } == long)
    }

    @Test func stillSickMeansNoProposal() {
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [run(-1, .intervals)]), sickDays: [day(-1), day(0)])
        #expect(propose(inputs) == nil)
    }

    @Test func aMissedWeekWithOnlyRaceDayAvailableKeepsTheRaceAlone() throws {
        let easy = run(-7, .easy, minutes: 30)
        let intervals = run(-5, .intervals)
        let long = run(-3, .long, minutes: 100)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        var inputs = WeekReplanner.Inputs(
            goal: goal(runs: [easy, intervals, long, race]), recordedRuns: [recording(-10, minutes: 60)],
            unavailableDays: Set((0...3).map(day))
        )
        #expect(propose(inputs) == nil)

        inputs.unavailableDays.remove(today)
        let proposal = try #require(propose(inputs))
        #expect(proposal.changes == [.moveRun(id: intervals.id, from: day(-5), target: today)])
        #expect(proposal.runs.first { $0.id == race.id } == race)
        #expect(proposal.notMadeUp == [.notMadeUp(id: long.id, day: day(-3), because: .raceSoon)])
    }

    @Test func raceWeekRequiresComparableEffortBeforeMovingIntervals() throws {
        let intervals = run(-5, .intervals, minutes: 45)
        let easy = run(0, .easy, minutes: 30)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        let previous = recording(-10)
        var inputs = WeekReplanner.Inputs(
            goal: goal(runs: [intervals, easy, race]), recordedRuns: [previous],
            unavailableDays: [day(1), day(2), day(3)]
        )
        let proposal = try #require(propose(inputs))
        let review = try #require(proposal.effortReviews.first)
        #expect(review.daysSinceRun == 10)
        #expect(review.minuteDifference == 15)
        #expect(proposal.requiresEasierChoice)
        #expect(proposal.easierApplied(to: inputs.goal).scheduledRuns.first { $0.id == intervals.id }?.purpose == .easy)
        #expect(proposal.runs.first { $0.id == race.id } == race)
        inputs.effortReports = [RunEffortReport(previous, sessionRPE: 8)]
        #expect(propose(inputs)?.requiresEasierChoice == true)
        let recent = recording(-2)
        inputs.recordedRuns = [recent]
        inputs.effortReports = [RunEffortReport(recent, sessionRPE: 8)]
        #expect(propose(inputs)?.requiresEasierChoice == false)
        inputs.recordedRuns = []
        #expect(propose(inputs)?.requiresEasierChoice == true)
        inputs.unavailableDays = [day(0), day(1), day(2), day(3)]
        #expect(propose(inputs) == nil)
    }

    @Test func normalWeekKeepsKeyMoveAndReportsReplacementDose() throws {
        let intervals = run(-1, .intervals, minutes: 45)
        let easy = run(1, .easy, minutes: 30)
        let proposal = try #require(propose(.init(goal: goal(runs: [intervals, easy]),
                                                     unavailableDays: Set((2...6).map(day)))))
        #expect(!proposal.requiresEasierChoice)
        #expect(proposal.effortReviews.first?.minuteDifference == 15)
        #expect(proposal.runs.first { $0.id == intervals.id }?.purpose == .intervals)
    }

    @Test func aMissedLongRunIsNotAddedInRaceWeek() throws {
        let missedLong = run(-3, .long, minutes: 100)
        let missedIntervals = run(-2, .intervals)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        let proposal = try #require(propose(.init(goal: goal(runs: [missedLong, missedIntervals, race]))))
        #expect(proposal.notMadeUp == [.notMadeUp(id: missedLong.id, day: day(-3), because: .raceSoon)])
        // The intervals keep two days clear of the race.
        #expect(proposal.changes == [.moveRun(id: missedIntervals.id, from: day(-2), target: day(0))])
        #expect(proposal.runs.first { $0.id == race.id } == race)
    }

    @Test func nothingMovesIntoTheTwoDaysBeforeARace() {
        let missedTempo = run(-1, .tempo)
        let race = PlannedRun(day: day(3), purpose: .race, distanceMeters: 5_000, racePriority: .primary)
        // Friday would be the first day two days after Tuesday; Friday and Saturday sit right before the race.
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [missedTempo, race]), unavailableDays: [day(1)])
        #expect(propose(inputs) == nil)
    }

    @Test func aStrengthFirstAthleteKeepsAMissedLegDay() throws {
        let missedLegs = PlannedStrength(day: day(-2), routineID: legs)
        let upperDay = PlannedStrength(day: day(1), routineID: upper)
        let tempo = run(3, .tempo)
        let proposal = try #require(propose(.init(
            goal: goal(runs: [tempo], strength: [missedLegs, upperDay], priority: .strength),
            unavailableDays: [day(2), day(3), day(4)]
        )))
        #expect(proposal.changes == [
            .moveStrength(id: missedLegs.id, routineID: legs, from: day(-2), target: day(0)),
        ])
        #expect(proposal.strength.first { $0.id == missedLegs.id }?.day == day(0))
        #expect(proposal.strength.first { $0.id == upperDay.id } == upperDay)
    }

    @Test func aRunningFirstAthleteLetsAMissedLiftGo() {
        let missedLegs = PlannedStrength(day: day(-2), routineID: legs)
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [], strength: [missedLegs], priority: .running))
        #expect(propose(inputs) == nil)
    }

    @Test func aLiftDoneLaterIsNotMissed() {
        let missedLegs = PlannedStrength(day: day(-2), routineID: legs)
        let start = day(-1).startDate(in: calendar).addingTimeInterval(18 * 3_600)
        let session = StrengthSession(
            name: "Legs", startedAt: start, endedAt: start.addingTimeInterval(3_600), routineID: legs
        )
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [], strength: [missedLegs]), sessions: [session])
        #expect(propose(inputs) == nil)
    }

    @Test func optionalRunsAreNeverMissed() {
        let optional = run(-1, .intervals, optional: true)
        #expect(propose(.init(goal: goal(runs: [optional, run(2, .easy)]))) == nil)
        #expect(WeekReplanner.priority(of: optional, goal: goal(runs: [])) == .optional)
    }

    @Test func missedEasyRunsAreLetGo() {
        #expect(propose(.init(goal: goal(runs: [run(-1, .easy), run(1, .tempo)]))) == nil)
    }

    @Test func aRecordedButUnlinkedRunIsNotMissed() {
        let intervals = run(-1, .intervals)
        #expect(propose(.init(goal: goal(runs: [intervals]), recordedRuns: [recording(-1)])) == nil)
    }

    @Test func completedSessionsStayUntouched() {
        let done = run(0, .tempo, done: true)
        let readiness: [CalendarDay: ReadinessLevel] = [day(-2): .amber, day(-1): .amber, day(0): .amber]
        let past = run(-2, .intervals, done: true)
        #expect(propose(.init(goal: goal(runs: [past, done]), readiness: readiness)) == nil)
    }

    @Test func twoMissedSessionsOnOneDayFindTheirOwnDays() throws {
        let intervals = run(-1, .intervals)
        let lift = PlannedStrength(day: day(-1), routineID: legs)
        let proposal = try #require(propose(.init(goal: goal(runs: [intervals], strength: [lift]))))
        #expect(proposal.changes == [
            .moveRun(id: intervals.id, from: day(-1), target: day(1)),
            .moveStrength(id: lift.id, routineID: legs, from: day(-1), target: day(3)),
        ])
        #expect(proposal.moveCosts.first { $0.id == intervals.id }?.nextKeyDay == day(3))
    }

    @Test func noFreeDayLeavesTheSessionMissedAndSaysWhy() {
        let intervals = run(-1, .intervals)
        // Each gap follows moderate legs: the shared model labels it a caution.
        let strength = [1, 3, 5].map { PlannedStrength(day: day($0), routineID: legs) }
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [intervals], strength: strength))
        #expect(propose(inputs) == nil)
    }

    @Test func unavailableDaysAndStrengthRestRemainExcluded() throws {
        let missed = PlannedStrength(day: day(-2), routineID: legs)
        let rest = PlannedStrength(day: day(1), routineID: nil)
        let proposal = try #require(propose(.init(
            goal: goal(runs: [], strength: [missed, rest]), unavailableDays: [day(0)]
        )))
        #expect(proposal.changes == [
            .moveStrength(id: missed.id, routineID: legs, from: day(-2), target: day(2)),
        ])
    }

    @Test func upperBodyRoutineCanShareAMovedRunsDay() throws {
        let intervals = run(-1, .intervals)
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest])
        let routine = Routine(name: "Upper", exerciseIDs: [exercise.id])
        let lift = PlannedStrength(day: day(1), routineID: routine.id)
        let proposal = try #require(propose(.init(
            goal: goal(runs: [intervals], strength: [lift]), routines: [routine], exercises: [exercise]
        )))
        #expect(proposal.changes == [.moveRun(id: intervals.id, from: day(-1), target: day(1))])
        #expect(proposal.evidence.contains(ConcurrentFatigue.evidence))
    }

    @Test func recordedHeavyLegsDelayAMovedRunEvenWhenRunningComesFirst() throws {
        let intervals = run(-1, .intervals)
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let start = day(0).startDate(in: calendar)
        let session = StrengthSession(
            name: "Legs", startedAt: start, endedAt: start.addingTimeInterval(3_600),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 100, reps: 6, rpe: 9)])]
        )
        let proposal = try #require(propose(.init(
            goal: goal(runs: [intervals], priority: .running), sessions: [session], exercises: [squat]
        )))
        #expect(proposal.changes == [.moveRun(id: intervals.id, from: day(-1), target: day(2))])
    }

    @Test func lifeStressLetsMissedKeySessionsGo() {
        let inputs = WeekReplanner.Inputs(goal: goal(runs: [run(-1, .intervals)]), lifeStress: true)
        #expect(propose(inputs) == nil)
    }

    @Test func applyingIsIdempotentAndReplanningAfterwardsChangesNothing() throws {
        let intervals = run(-1, .intervals)
        let original = goal(runs: [intervals, run(1, .easy, minutes: 30), run(3, .long, minutes: 90)])
        let proposal = try #require(propose(.init(goal: original)))
        let applied = proposal.applied(to: original)
        #expect(proposal.applied(to: applied) == applied)
        #expect(propose(.init(goal: applied)) == nil)
        // The same situation gives the same key, so a declined proposal can be recognised.
        #expect(propose(.init(goal: original))?.key == proposal.key)
        #expect(applied.scheduledRuns.map(\.id) == original.scheduledRuns.map(\.id))
    }

    @Test func prioritiesFollowTheGoal() {
        let tempo = run(1, .tempo)
        let lift = PlannedStrength(day: day(1), routineID: legs)
        #expect(WeekReplanner.priority(of: tempo, goal: goal(runs: [])) == .key)
        #expect(WeekReplanner.priority(of: tempo, goal: goal(runs: [], priority: .strength)) == .supporting)
        #expect(WeekReplanner.priority(of: lift, goal: goal(runs: [], priority: .running)) == .supporting)
        #expect(WeekReplanner.priority(of: lift, goal: goal(runs: [])) == .key)
        #expect(WeekReplanner.priority(of: run(4, .race), goal: goal(runs: [], priority: .strength)) == .key)
        #expect(WeekReplanner.priority(of: run(1, .easy), goal: goal(runs: [])) == .supporting)
    }
}
