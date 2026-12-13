import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

/// The running block's optional routines (skill, mobility) on Today: offered as extras, never the main
/// recommendation, hidden on rest days.
@MainActor
@Suite("Today's optional routines")
struct TodayOptionalRoutineTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_795_000_000)
    private let format = Format(locale: Locale(identifier: "en_US"))
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let stretch = Exercise(name: "Pigeon Stretch", primaryMuscles: [.glutes])
    private let hipMobility = Routine(name: "Hip mobility", exerciseIDs: [], kind: .mobility)
    private let handstand = Routine(name: "Handstand practice", exerciseIDs: [], kind: .skill)

    private struct NeutralSource: MetricsSource {
        let kind = DataSourceKind.appleHealth
        let day: CalendarDay
        func isAvailable() async -> Bool { true }
        func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
            var metrics = DailyMetrics(day: day, sources: [.appleHealth])
            metrics.sleepSeconds = 8 * 3_600
            return [metrics]
        }
        func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    }

    private func load(
        sessionsPerWeek: Int = 2, optional: [Routine], sessions: [StrengthSession] = [], sick: Bool = false,
        blockOptionalIDs: [UUID]? = nil
    ) async throws -> (TodayModel, main: Routine) {
        let main = Routine(name: "Lower", exerciseIDs: [squat.id])
        let store = TestStore(exercises: [squat, stretch], sessions: sessions, routines: [main] + optional)
        let block = TrainingBlock(
            focus: .strength, start: today.adding(days: -3, calendar: calendar), plannedWeeks: 6, isDeclared: true,
            name: "Strength", routineIDs: sessionsPerWeek > 0 ? [main.id] : [], sessionsPerWeek: sessionsPerWeek,
            optionalRoutineIDs: blockOptionalIDs ?? optional.map(\.id)
        )
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let checkIns = CheckInStore(sick ? [CheckIn(day: today, isSick: true)] : [])
        let model = TodayModel(
            sources: [NeutralSource(day: today)], checkIns: checkIns, profiles: store, workouts: store,
            exercises: store, routines: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        return (model, main)
    }

    private func session(of routine: Routine, endingSecondsAgo seconds: Double) -> StrengthSession {
        StrengthSession(
            name: routine.name, startedAt: now.addingTimeInterval(-seconds - 600),
            endedAt: now.addingTimeInterval(-seconds),
            entries: [ExerciseEntry(exerciseID: stretch.id, sets: [WorkoutSet(weightKg: nil, reps: 10)])],
            routineID: routine.id
        )
    }

    @Test func theBlocksOptionalRoutinesAreOfferedAsOptionalExtras() async throws {
        let (model, main) = try await load(optional: [hipMobility, handstand])

        #expect(model.optionalRoutineExtras.map(\.title) == ["Optional: Hip mobility", "Optional: Handstand practice"])
        #expect(model.optionalRoutineExtras.map(\.detail)
            == ["Mobility · Not counted in your week", "Skill · Not counted in your week"])
        #expect(model.optionalRoutineExtras.map(\.routine) == [hipMobility, handstand])
        #expect(model.nextAction == .startStrength(main))
        #expect(model.visibleBlocks.count <= TodayModel.blockBudget)
    }

    @Test func aBlockWithoutOptionalRoutinesOffersNone() async throws {
        let (model, _) = try await load(optional: [])
        #expect(model.optionalRoutineExtras.isEmpty)
    }

    @Test func aSkippedOptionalSkillRoutineShowsItsGoalAsUnknownWithoutAdherencePenalty() async throws {
        let goalRoutine = Routine(name: "Hang", exerciseIDs: [stretch.id], kind: .skill,
                                  skillGoal: SkillGoal(measure: .holdSeconds, exerciseID: stretch.id, target: 30))
        let (model, _) = try await load(optional: [goalRoutine])
        let extra = try #require(model.optionalRoutineExtras.first)

        #expect(extra.skillProgress?.status == .unknown)
        #expect(extra.detail.contains("Not counted in your week"))
        #expect(extra.detail.contains("Hold target: 30 s"))
        #expect(extra.detail.contains("Unknown"))
    }

    @Test func anOptionalRoutineThatNoLongerExistsIsLeftOut() async throws {
        let (model, _) = try await load(optional: [hipMobility], blockOptionalIDs: [UUID(), hipMobility.id])
        #expect(model.optionalRoutineExtras.map(\.routine) == [hipMobility])
    }

    @Test func aBlockWithNoStrengthSessionsStillOffersItsOptionalRoutine() async throws {
        let (model, _) = try await load(sessionsPerWeek: 0, optional: [hipMobility])

        #expect(model.optionalRoutineExtras.map(\.title) == ["Optional: Hip mobility"])
        #expect(model.visibleBlocks.contains(.scheduledPlan))
        if case .startStrength = model.nextAction { Issue.record("An optional routine must not be the main action") }
    }

    @Test func nothingIsOfferedWhenTheCheckInCallsForRest() async throws {
        let (model, _) = try await load(optional: [hipMobility], sick: true)

        #expect(model.nextAction == .rest)
        #expect(model.optionalRoutineExtras.isEmpty)
    }

    @Test func nothingIsOfferedOnceRestIsLogged() async throws {
        let (model, _) = try await load(optional: [hipMobility])
        #expect(!model.optionalRoutineExtras.isEmpty)
        await model.logRest(now: now)
        #expect(model.restLoggedToday)
        #expect(model.optionalRoutineExtras.isEmpty)
    }

    @Test func anExtraDoneTodayIsNotOfferedAgain() async throws {
        let done = session(of: hipMobility, endingSecondsAgo: 1_800)
        let (model, _) = try await load(optional: [hipMobility, handstand], sessions: [done])
        #expect(model.optionalRoutineExtras.map(\.routine) == [handstand])
    }

    @Test func doingAnExtraDoesNotMoveThePlansRotation() async throws {
        let done = session(of: hipMobility, endingSecondsAgo: 86_400 * 2)
        let (model, main) = try await load(optional: [hipMobility], sessions: [done])
        #expect(model.nextAction == .startStrength(main))
    }
}
