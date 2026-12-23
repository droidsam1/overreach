import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

/// Once the athlete has trained today, Today stops recommending more training unless the plan has another session.
@MainActor
@Suite("Today after training")
struct TrainedTodayTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!  // swiftlint:disable:this force_unwrapping
        return calendar
    }()
    /// Thursday afternoon, so a morning session has finished.
    private let now = Date(timeIntervalSince1970: 1_790_259_200)
    private let format = Format(locale: Locale(identifier: "en_US"))
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }
    private var morning: Date { calendar.startOfDay(for: now).addingTimeInterval(8 * 3_600) }
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)

    private var lift: StrengthSession {
        StrengthSession(
            name: "Lower", startedAt: morning, endedAt: morning.addingTimeInterval(3_600),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 100, reps: 5, rpe: 8)])]
        )
    }

    private var run: RunActivity {
        RunActivity(id: "r1", source: .appleHealth, startedAt: morning, durationSeconds: 1_800, distanceMeters: 5_000)
    }

    private func model(sessions: [StrengthSession] = [], runs: [RunActivity] = []) async -> TodayModel {
        let store = TestStore(exercises: [squat], sessions: sessions)
        let model = TodayModel(
            sources: [RestedSource(day: today, runs: runs)], workouts: store, exercises: store,
            calendar: calendar, format: format
        )
        await model.load(now: now)
        return model
    }

    @Test(arguments: [0, 1, 2])
    func recognizesRunWalkDespiteAnOlderOptionalRun(offset: Int) async throws {
        let tomorrow = today.adding(days: 1, calendar: calendar)
        func planned(_ day: CalendarDay, work: Int) -> PlannedRun {
            PlannedRun(
                day: day, purpose: .easy, durationMinutes: 16 + work * 3,
                prescription: .init(repetitions: 3, recoverySeconds: 120, intensityBasis: nil, intensityTarget: nil,
                                    structure: .init(warmUpMinutes: 5, coolDownMinutes: 5,
                                                     workSeconds: work * 60, recovery: .walk)),
                originalDay: day == today ? tomorrow : nil, isOptional: true
            )
        }
        let older = planned(today.adding(days: -1, calendar: calendar), work: 4)
        let target = planned(today.adding(days: offset, calendar: calendar), work: 2)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([older, target])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let activity = RunActivity(
            id: "run", source: .garmin, startedAt: morning, durationSeconds: 1_502, distanceMeters: 3_495,
            movingDurationSeconds: 1_403, runWalk: .init(
                running: .init(distanceMeters: 2_725, durationSeconds: 899, segments: 6),
                walking: .init(distanceMeters: 748, durationSeconds: 524, segments: 10)
            )
        )
        let model = TodayModel(sources: [RestedSource(day: today, runs: [activity])], profiles: store,
                               workouts: store, exercises: store, calendar: calendar, format: format)
        for _ in 0..<2 {
            await model.load(now: now)
            let entries = try #require(try await store.profile().goal?.scheduledRuns)
            #expect(entries.first == older)
            #expect(entries.last?.day == today)
            #expect(entries.last?.completion?.matches(activity) == true)
            #expect(model.nextAction == .trainedToday)
            #expect(model.doneToday?.sessions.count == 1)
            #expect(model.doneToday?.title == "Run completed early")
        }
    }

    @Test func recognizesAnEarlyLiftWithoutAnyRuns() async throws {
        var session = lift
        session.routineID = UUID()
        let entry = PlannedStrength(day: today.adding(days: 2, calendar: calendar), routineID: session.routineID)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([entry])
        let store = TestStore(exercises: [squat], sessions: [session])
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [RestedSource(day: today, runs: [])], profiles: store,
                               workouts: store, exercises: store, calendar: calendar, format: format)
        await model.load(now: now)
        #expect(try await store.profile().goal?.scheduledStrength.first?.day == today)
        #expect(model.doneToday?.title.hasSuffix("completed early") == true)
        let restored = PlannedStrength(id: entry.id, day: entry.day, routineID: entry.routineID,
                                       excludedCompletionDay: today)
        goal.setStrengthSchedule([restored])
        try await store.save(AthleteProfile(goal: goal))
        await model.load(now: now)
        #expect(try await store.profile().goal?.scheduledStrength == [restored])
        #expect(model.nextAction == .trainedToday)
    }

    @Test func aLiftTodayMeansNoSecondRecommendation() async {
        let model = await model(sessions: [lift])
        #expect(model.readinessLevel == .green)
        #expect(model.nextAction == .trainedToday)
        #expect(model.whyHeading == "You've trained today. Recovery is part of the plan.")
        #expect(model.heroTitle == "You've trained today. Recovery is part of the plan.")
        #expect(model.primaryActionTitle() == "Log another workout")
    }

    @Test func aRunTodayMeansNoSecondRecommendation() async {
        let model = await model(runs: [run])
        #expect(model.nextAction == .trainedToday)
    }

    @Test func greenReadinessWithoutABookingSaysReadyToTrain() async {
        let model = await model()
        #expect(model.nextAction != .trainedToday)
        #expect(model.heroTitle == "Ready to train.")
    }

    @Test func ambiguousRunReviewTakesPriorityOverUndatedStrength() async throws {
        let routine = Routine(name: "Routine A")
        let block = TrainingBlock(focus: .strength, start: today.adding(days: -3, calendar: calendar),
                                  plannedWeeks: 4, isDeclared: true, routineIDs: [routine.id], sessionsPerWeek: 2)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([30, 32].map {
            PlannedRun(day: today, purpose: .easy, durationMinutes: $0, isOptional: true)
        })
        let run = RunActivity(id: "run", source: .garmin, startedAt: morning,
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let store = TestStore(exercises: [squat], routines: [routine])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let model = TodayModel(
            sources: [RestedSource(day: today, runs: [run])], profiles: store, workouts: store, exercises: store,
            routines: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        #expect(model.runLinkSuggestions.count == 2)
        #expect(model.nextAction == .reviewRun)
        #expect(model.doneToday?.sessions.count == 1)
        #expect(model.heroReason.contains("This run is recorded."))
    }

    @Test func declaredStrengthIsPendingUntilItsConfirmedDay() async throws {
        let first = Routine(name: "Routine A")
        let second = Routine(name: "Routine B")
        let block = TrainingBlock(focus: .strength, start: today.adding(days: -3, calendar: calendar),
                                  plannedWeeks: 4, isDeclared: true, routineIDs: [first.id, second.id],
                                  sessionsPerWeek: 2)
        let run = PlannedRun(day: today.adding(days: 3, calendar: calendar), purpose: .easy, isOptional: true)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        let yesterday = morning.addingTimeInterval(-86_400)
        let done = StrengthSession(name: first.name, startedAt: yesterday, endedAt: yesterday.addingTimeInterval(3_600),
                                   routineID: first.id)
        let store = TestStore(exercises: [squat], sessions: [done], routines: [first, second])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let model = TodayModel(
            sources: [RestedSource(day: today, runs: [])], profiles: store, workouts: store, exercises: store,
            routines: store, calendar: calendar, format: format
        )
        await model.load(now: now)

        #expect(model.readinessLevel == .green)
        #expect(model.nextAction == .startStrength(second))
        #expect(model.heroTitle == "Strength pending this week")
        #expect(model.heroReason.hasPrefix("Routine B is pending for the block week Sep 21"))
        #expect(model.heroReason.hasSuffix("27."))
        #expect(model.scheduledStrengthToday == nil)

        goal.setStrengthSchedule([
            PlannedStrength(day: today.adding(days: -2, calendar: calendar), routineID: second.id),
            PlannedStrength(day: today.adding(days: 1, calendar: calendar), routineID: first.id)
        ])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load(now: now)
        #expect(model.nextAction == .startStrength(second))
        #expect(model.heroTitle == "Strength pending this week")

        let tomorrow = today.adding(days: 1, calendar: calendar)
        goal.setStrengthSchedule([PlannedStrength(day: tomorrow, routineID: second.id)])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load(now: now)
        #expect(model.nextAction != .startStrength(second))
        #expect(model.scheduledStrengthToday == nil)

        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: second.id)])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        await model.load(now: now)
        #expect(model.nextAction == .startStrength(second))
        #expect(model.scheduledStrengthToday != nil)
        #expect(model.heroTitle == "Train as planned.")
    }

    @Test func aSessionFromYesterdayDoesNotCount() async {
        var yesterday = lift
        yesterday.startedAt = morning.addingTimeInterval(-86_400)
        yesterday.endedAt = morning.addingTimeInterval(-86_400 + 3_600)
        let model = await model(sessions: [yesterday])
        #expect(model.nextAction != .trainedToday)
    }

    @Test func heavyLegsYesterdayHoldBackAnUnplannedRun() async throws {
        var legs = lift
        legs.startedAt = morning.addingTimeInterval(-86_400)
        legs.endedAt = morning.addingTimeInterval(-86_400 + 3_600)
        legs.entries = [ExerciseEntry(exerciseID: squat.id, sets: Array(
            repeating: WorkoutSet(weightKg: 100, reps: 5, rpe: 7), count: 8
        ))]
        let model = await model(sessions: [legs])
        let option = try #require(model.runningOption)
        #expect(!option.isOptional)
        #expect(option.advice == "Leave the run for another day, or keep to a walk.")
        #expect(option.context
            == "You trained your legs hard yesterday. An extra run now adds load without a plan behind it.")
    }

    @Test func noLegsMeansNoHoldBack() async {
        let model = await model()
        #expect(model.runningOption?.advice != "Leave the run for another day, or keep to a walk.")
    }
}

private struct RestedSource: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let day: CalendarDay
    let runs: [RunActivity]

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [.appleHealth])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { runs }
}
