import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

private actor LegsSource: MetricsSource {
    nonisolated let kind = DataSourceKind.appleHealth
    let days: [DailyMetrics]
    let activities: [RunActivity]

    init(days: [DailyMetrics], activities: [RunActivity] = []) {
        self.days = days
        self.activities = activities
    }

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { (start...end).contains($0.startedAt) }
    }
}

/// An undated strength rotation next to planned runs from an AI plan: a hard run that asked to avoid the day after
/// leg work is eased when the legs really worked yesterday (ADR-0054).
@MainActor
@Suite("Today with planned runs and an undated strength rotation")
struct TodayHybridCoordinationTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    private let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    private func metrics() -> DailyMetrics {
        var metrics = DailyMetrics(day: today, sources: [.appleHealth])
        metrics.sleepSeconds = 5 * 3_600
        return metrics
    }

    private func legSession(hoursAgo: Double) -> StrengthSession {
        let start = now.addingTimeInterval(-hoursAgo * 3_600)
        let sets = Array(repeating: WorkoutSet(weightKg: 100, reps: 5, rpe: 8), count: 8)
        return StrengthSession(name: "Legs", startedAt: start, endedAt: start.addingTimeInterval(3_600),
                               entries: [ExerciseEntry(exerciseID: squat.id, sets: sets)])
    }

    private func model(legsAgo hours: Double?, spaced: Bool, purpose: PlannedRun.Purpose = .tempo) async throws
        -> TodayModel {
        let session = TrainingBlock.RunSession(key: "quality", purpose: purpose, durationMinutes: 40,
                                               avoidsDayAfterLowerBody: spaced)
        let block = TrainingBlock(focus: .strength, start: today.adding(days: -2, calendar: calendar),
                                  plannedWeeks: 4, isDeclared: true, planKey: "base", runSessions: [session])
        let run = PlannedRun(id: TrainingBlock.runID(blockKey: "base", session: "quality", week: 1), day: today,
                             purpose: purpose, durationMinutes: 40)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([run])
        let store = TestStore(exercises: [squat], sessions: hours.map { [legSession(hoursAgo: $0)] } ?? [])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let source = LegsSource(days: [metrics()], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-2 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, workouts: store, exercises: store,
                               calendar: calendar)
        await model.load(now: now)
        return model
    }

    @Test func aSpacedQualityRunAfterHeavyLegsSaysSoAndOffersTheEasyRunAndTheMove() async throws {
        let model = try await model(legsAgo: 24, spaced: true)
        let option = try #require(model.runningOption)
        #expect(option.context == "You trained your legs hard yesterday, "
            + "and this run was planned to avoid the day after leg work.")
        #expect(option.advice == "Try 15 min at a conversational pace in place of the planned session.")
        #expect(option.adjustment?.minutes == 15)
        #expect(option.adjustment?.moveDay != nil)
        #expect(option.evidence == EvidenceLevel.heuristic.displayName)
    }

    @Test func aRealRotationDoneOnOtherDaysKeepsItsOrderNextToThePlannedRun() async throws {
        let upper = Routine(name: "Upper")
        let lower = Routine(name: "Lower", exerciseIDs: [squat.id])
        // Lower was lifted yesterday, whatever day it was first meant for: upper is next, and the run is eased.
        var legs = legSession(hoursAgo: 24)
        legs.routineID = lower.id
        let session = TrainingBlock.RunSession(key: "quality", purpose: .tempo, durationMinutes: 40,
                                               avoidsDayAfterLowerBody: true)
        let block = TrainingBlock(focus: .strength, start: today.adding(days: -2, calendar: calendar),
                                  plannedWeeks: 4, isDeclared: true, routineIDs: [lower.id, upper.id],
                                  sessionsPerWeek: 2, planKey: "base", runSessions: [session])
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([PlannedRun(
            id: TrainingBlock.runID(blockKey: "base", session: "quality", week: 1), day: today, purpose: .tempo,
            durationMinutes: 40
        )])
        let store = TestStore(exercises: [squat], sessions: [legs], routines: [upper, lower])
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        let source = LegsSource(days: [metrics()], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-2 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, workouts: store, exercises: store,
                               routines: store, calendar: calendar)
        await model.load(now: now)

        #expect(model.runningOption?.context?.contains("planned to avoid the day after leg work") == true)
        #expect(model.nextAction == .startStrength(upper))
    }

    @Test func withoutTheRequestOrTheHeavyLegsTheRunIsNotBlamedOnTheLegs() async throws {
        for (hours, spaced) in [(24.0, false), (nil, true), (60.0, true)] as [(Double?, Bool)] {
            let option = try await model(legsAgo: hours, spaced: spaced).runningOption
            let said = option?.context?.contains("planned to avoid the day after leg work") == true
            #expect(!said, "\(String(describing: hours)) \(spaced)")
        }
    }
}
