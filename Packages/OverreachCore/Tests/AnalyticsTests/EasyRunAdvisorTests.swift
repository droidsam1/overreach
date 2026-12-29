import Analytics
import Domain
import Foundation
import Testing

@Suite("Easy running advice")
struct EasyRunAdvisorTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 11, day: 20)
    private var now: Date { today.startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func run(daysAgo: Int, minutes: Double, source: DataSourceKind = .garmin, id: String = "1") -> RunActivity {
        RunActivity(id: id, source: source, startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400 - 3_600),
                    durationSeconds: minutes * 60, distanceMeters: 4_000)
    }

    private func decision(
        level: ReadinessLevel = .amber, reasons: [ReadinessReason] = [.shortSleep(hours: 5)],
        schedule: [PlannedRun] = [], runs: [RunActivity], withMetrics: Bool = true, painFree: Bool = false,
        runningBreak: DetectedDeload? = nil, strength: [PlannedStrength] = [],
        priority: DisciplinePriority = .balanced, lowerBody: LowerBodyLoad.Level = .none,
        legSpacedRuns: Set<UUID> = [], rotation: RotationProjection? = nil
    ) -> EasyRunAdvisor.Decision? {
        var metrics = DailyMetrics(day: today)
        metrics.sleepSeconds = (level == .green ? 8 : 5) * 3_600
        return EasyRunAdvisor.advise(
            goal: RunningGoal(distanceMeters: 5_000, targetSeconds: 900, aimsForPainFree: painFree),
            targetDay: nil, schedule: schedule, readiness: Readiness(level: level, reasons: reasons),
            metrics: withMetrics ? metrics : nil, runs: runs, now: now, calendar: calendar, runningBreak: runningBreak,
            strength: strength, priority: priority, lowerBody: lowerBody, rotation: rotation,
            legSpacedRuns: legSpacedRuns
        )
    }

    @Test func adjustsIntervalsFromActualRecentRunsAndThePlannedDuration() {
        let plan = PlannedRun(day: today, purpose: .intervals, durationMinutes: 24)
        let runs = [run(daysAgo: 2, minutes: 40), run(daysAgo: 4, minutes: 35, id: "2"),
                    run(daysAgo: 2, minutes: 40, source: .appleHealth, id: "mirror")]
        #expect(decision(schedule: [plan], runs: runs) == .example(minutes: 18, plan: plan, isToday: true, recentRuns: 2))
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: runs) == nil)
    }

    @Test func protectsRestAndCompetition() {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        #expect(decision(schedule: [PlannedRun(day: today, purpose: .rest)], runs: []) == .plannedRest)
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        let race = PlannedRun(day: tomorrow, purpose: .race)
        #expect(decision(schedule: [easy, race], runs: []) == .nearEvent)
        #expect(decision(level: .red, runs: [run(daysAgo: 1, minutes: 40)]) == nil)
    }

    @Test func anOptionalRunLeavesRoomForTomorrowsQualitySession() {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        let plan = PlannedRun(day: tomorrow, purpose: .intervals, durationMinutes: 45)
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: [run(daysAgo: 2, minutes: 40)])
            == .example(minutes: 15, plan: plan, isToday: false, recentRuns: 1))
    }

    @Test func fatigueExplainsOnlyAnUnsupportedExample() {
        let runs = [run(daysAgo: 4, minutes: 30)]
        let tired = ReadinessReason.lowEnergy(score: 1)
        #expect(decision(reasons: [tired], runs: runs) == .withheldForFatigue(tired))
        #expect(decision(reasons: [.unusualFatigue], runs: runs) == .withheldForFatigue(.unusualFatigue))
        #expect(decision(reasons: [.shortSleep(hours: 5), tired], runs: runs)
            == .example(minutes: 22, plan: nil, isToday: false, recentRuns: 1))
        #expect(decision(reasons: [.shortSleep(hours: 5), tired, .highSoreness(score: 3)], runs: runs) == nil)
        #expect(decision(reasons: [tired], runs: []) == nil)
        let plan = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        #expect(decision(reasons: [tired], schedule: [plan], runs: runs) == nil)
    }

    @Test func leavesDoubleDaysForReviewAndSuppressesAnExtraRunAfterConfirmedCompletion() {
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 25)
        let tempo = PlannedRun(day: today, purpose: .tempo, durationMinutes: 30)
        let previous = run(daysAgo: 2, minutes: 40)
        #expect(decision(schedule: [easy, tempo], runs: [previous]) == .multipleToday)
        let done = PlannedRun(day: today, purpose: .easy, completion: PlannedRunCompletion(run(daysAgo: 0, minutes: 25)))
        #expect(decision(schedule: [done, tempo], runs: [previous]) == nil)
    }

    @Test func returnSuggestsEasyRunsAndDoesNotCountMirrorsTwice() {
        let rest = DetectedDeload(
            start: today.adding(days: -24, calendar: calendar), end: today.adding(days: -4, calendar: calendar),
            reason: .noTraining, needsConfirmation: false, discipline: .running
        )
        let first = run(daysAgo: 3, minutes: 25)
        let mirror = run(daysAgo: 3, minutes: 25, source: .appleHealth, id: "mirror")
        let second = run(daysAgo: 1, minutes: 25, id: "second")
        let plan = PlannedRun(day: today, purpose: .intervals, durationMinutes: 40)
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: [], runningBreak: rest)
            == .returningFromBreak(replacePlanned: true))
        #expect(decision(runs: [first, mirror], runningBreak: rest) == .returningFromBreak(replacePlanned: false))
        #expect(decision(level: .green, reasons: [], schedule: [plan],
                         runs: [first, mirror, second], runningBreak: rest) == nil)
        let race = PlannedRun(day: today, purpose: .race)
        #expect(decision(schedule: [race], runs: [], runningBreak: rest) == .raceToday)
        #expect(decision(level: .red, runs: [], runningBreak: rest) == nil)
    }

    @Test func respectsStrengthPriorityOnFreeAndDoubleDays() {
        let lifting = PlannedStrength(day: today, routineID: UUID())
        let long = PlannedRun(day: today, purpose: .long, durationMinutes: 60)
        let runs = [run(daysAgo: 2, minutes: 40)]
        #expect(decision(runs: runs, strength: [lifting]) == .scheduledStrength)
        #expect(decision(schedule: [long], runs: runs, strength: [lifting])
            == .example(minutes: 15, plan: long, isToday: true, recentRuns: 1))
        #expect(decision(schedule: [long], runs: runs, strength: [lifting], priority: .running)
            == .example(minutes: 30, plan: long, isToday: true, recentRuns: 1))
    }

    @Test func findsRoomForAMovedQualityRunAroundRestRaceAndStrength() {
        let original = PlannedRun(day: today, purpose: .intervals)
        let race = PlannedRun(day: today.adding(days: 3, calendar: calendar), purpose: .race)
        let rest = PlannedRun(day: today.adding(days: 5, calendar: calendar), purpose: .rest)
        var goal = TrainingGoal(kind: .hybrid, nextRun: original)
        goal.setRunningSchedule([original, race, rest])
        let sixthDay = today.adding(days: 6, calendar: calendar)
        #expect(EasyRunAdvisor.rescheduleDay(for: original, goal: goal, calendar: calendar) == sixthDay)

        goal.setStrengthSchedule([PlannedStrength(day: sixthDay, routineID: UUID())])
        #expect(EasyRunAdvisor.rescheduleDay(for: original, goal: goal, calendar: calendar) == nil)
        goal.priority = .running
        #expect(EasyRunAdvisor.rescheduleDay(for: original, goal: goal, calendar: calendar) == sixthDay)
    }

    @Test func projectedLegWorkScreensMoveDatesButDatedStrengthWins() {
        let run = PlannedRun(day: today, purpose: .tempo)
        let leg = SessionRotation.Slot(id: UUID().uuidString, name: "Legs")
        let upper = SessionRotation.Slot(id: UUID().uuidString, name: "Upper")
        let projection = RotationProjection(
            cadenceDays: 2,
            last: .init(day: today.adding(days: -1, calendar: calendar), slot: upper, demand: .none),
            upcoming: [
                .init(day: today.adding(days: 2, calendar: calendar), slot: leg, demand: .heavy),
                .init(day: today.adding(days: 3, calendar: calendar), slot: upper, demand: .none),
                .init(day: today.adding(days: 4, calendar: calendar), slot: upper, demand: .none),
                .init(day: today.adding(days: 5, calendar: calendar), slot: upper, demand: .none),
            ]
        )
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([run])
        #expect(EasyRunAdvisor.rescheduleDay(for: run, goal: goal, rotation: projection, calendar: calendar)
            == today.adding(days: 4, calendar: calendar))

        goal.setStrengthSchedule([PlannedStrength(day: today.adding(days: 2, calendar: calendar), routineID: UUID())])
        #expect(EasyRunAdvisor.rescheduleDay(for: run, goal: goal, rotation: projection, calendar: calendar)
            == today.adding(days: 4, calendar: calendar))
    }

    @Test func anOptionalRunNeverGetsAMoveOfferEvenWithProjectedLegWork() {
        let optional = PlannedRun(day: today, purpose: .tempo, isOptional: true)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([optional])
        #expect(EasyRunAdvisor.rescheduleDay(for: optional, goal: goal, calendar: calendar) == nil)
    }

    @Test func projectedRotationExplainsTheScheduleConflictWithoutBiometrics() {
        let plan = PlannedRun(day: today, purpose: .tempo)
        let slot = SessionRotation.Slot(id: UUID().uuidString, name: "Legs")
        let rotation = RotationProjection(
            cadenceDays: 2,
            last: .init(day: today.adding(days: -2, calendar: calendar), slot: slot, demand: .heavy),
            upcoming: [.init(day: today.adding(days: 1, calendar: calendar), slot: slot, demand: .heavy)]
        )
        #expect(decision(reasons: [], schedule: [plan], runs: [run(daysAgo: 2, minutes: 40)], withMetrics: false,
                         legSpacedRuns: [plan.id], rotation: rotation)
            == .strengthConflict(plan: plan))
    }

    @Test func keepsAnEasyRunWhenTheGreenDayDoseAlreadyFits() {
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 20)
        let runs = [run(daysAgo: 2, minutes: 40)]
        #expect(decision(level: .green, reasons: [], schedule: [easy], runs: runs)
            == .example(minutes: 20, plan: easy, isToday: true, recentRuns: 1))
        #expect(decision(schedule: [easy], runs: runs)
            == .example(minutes: 15, plan: easy, isToday: true, recentRuns: 1))
    }

    @Test func asksForUsableRecoveryAndRecentRunningBeforeSuggestingMinutes() {
        let recent = [run(daysAgo: 1, minutes: 40)]
        #expect(decision(runs: recent, withMetrics: false) == nil)
        #expect(decision(runs: [run(daysAgo: 15, minutes: 40)]) == .familiarEffort)
        #expect(decision(runs: recent + [run(daysAgo: 0, minutes: 30, id: "today")]) == nil)
        #expect(decision(runs: recent, painFree: true) == .example(minutes: 20, plan: nil, isToday: false, recentRuns: 1))
        #expect(decision(reasons: [.highSoreness(score: 3)], runs: recent) == nil)
    }

    @Test func legsWorkedHoldBackAnUnplannedRun() {
        let runs = [run(daysAgo: 2, minutes: 30)]
        #expect(decision(runs: runs, lowerBody: .today) == .lowerBodyRecovery(.today))
        #expect(decision(runs: runs, lowerBody: .yesterdayHeavy) == .lowerBodyRecovery(.yesterdayHeavy))
        #expect(decision(runs: [], lowerBody: .today) == .lowerBodyRecovery(.today))
    }

    @Test func aPlannedRunStaysButShort() {
        let plan = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        let runs = [run(daysAgo: 2, minutes: 40)]
        #expect(decision(schedule: [plan], runs: runs, lowerBody: .today)
            == .example(minutes: 15, plan: plan, isToday: true, recentRuns: 1))
    }

    @Test func runningPriorityIgnoresTheLegs() {
        let runs = [run(daysAgo: 2, minutes: 30)]
        #expect(decision(runs: runs, priority: .running, lowerBody: .today) != .lowerBodyRecovery(.today))
    }

    // MARK: Hybrid coordination: a planned run that avoids the day after leg work

    @Test func aPlannedQualityRunThatAvoidsTheDayAfterLegsIsEasedOnAGreenDay() {
        let plan = PlannedRun(day: today, purpose: .tempo, durationMinutes: 40)
        let runs = [run(daysAgo: 2, minutes: 40)]
        let spaced: Set<UUID> = [plan.id]
        // Without the session's request a green day keeps the run; with it the heavy legs yesterday are said.
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: runs, lowerBody: .yesterdayHeavy) == nil)
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: runs, lowerBody: .yesterdayHeavy,
                         legSpacedRuns: spaced)
            == .heavyLegsBeforePlannedRun(plan: plan, minutes: 15))
        #expect(decision(schedule: [plan], runs: runs, lowerBody: .yesterdayHeavy, legSpacedRuns: spaced)
            == .heavyLegsBeforePlannedRun(plan: plan, minutes: 15))
        // No recent run to base minutes on: the athlete is still told.
        #expect(decision(level: .green, reasons: [], schedule: [plan], runs: [], lowerBody: .yesterdayHeavy,
                         legSpacedRuns: spaced)
            == .heavyLegsBeforePlannedRun(plan: plan, minutes: nil))
    }

    @Test func theLegSpacingOnlyAppliesToHardRunsAfterHeavyLegsAndNotToRunningFirst() {
        let tempo = PlannedRun(day: today, purpose: .tempo, durationMinutes: 40)
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 20)
        let runs = [run(daysAgo: 2, minutes: 40)]
        let spaced: Set<UUID> = [tempo.id, easy.id]
        #expect(decision(level: .green, reasons: [], schedule: [easy], runs: runs, lowerBody: .yesterdayHeavy,
                         legSpacedRuns: spaced)
            == .example(minutes: 15, plan: easy, isToday: true, recentRuns: 1))
        #expect(decision(level: .green, reasons: [], schedule: [tempo], runs: runs, lowerBody: .none,
                         legSpacedRuns: spaced) == nil)
        #expect(decision(level: .green, reasons: [], schedule: [tempo], runs: runs, priority: .running,
                         lowerBody: .yesterdayHeavy, legSpacedRuns: spaced) == nil)
    }

    @Test func anOptionalRunIsNeverRescheduled() {
        let optional = PlannedRun(day: today, purpose: .long, durationMinutes: 60, isOptional: true)
        var goal = TrainingGoal(kind: .hybrid, nextRun: optional)
        goal.setRunningSchedule([optional])
        #expect(EasyRunAdvisor.rescheduleDay(for: optional, goal: goal, calendar: calendar) == nil)
        let required = PlannedRun(day: today, purpose: .long, durationMinutes: 60)
        goal.setRunningSchedule([required])
        #expect(EasyRunAdvisor.rescheduleDay(for: required, goal: goal, calendar: calendar) != nil)
    }
}
