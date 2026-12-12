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
