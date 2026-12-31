import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

private actor LogStore: CycleLogRepository {
    let log: CycleDayLog
    init(_ log: CycleDayLog) { self.log = log }
    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        range.contains(log.day) ? [log] : []
    }
    func save(_ log: CycleDayLog) async throws {}
    func deleteCycleLog(on day: CalendarDay) async throws {}
    func deleteAllCycleLogs() async throws {}
}

/// The option chosen on Today shapes the session, never the stored routine (S9).
@MainActor
@Suite("Workout with a session option")
struct WorkoutCycleOptionTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    private struct Started {
        let model: WorkoutModel
        let store: TestStore
        let routine: Routine
    }

    private func start(
        _ option: CycleSessionOption?, cramps: Int = 2
    ) async throws -> Started {
        let routine = Routine(name: "Push", exerciseIDs: [bench.id])
        let lastTime = StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-3 * 86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: (0..<3).map { _ in
                WorkoutSet(weightKg: 60, reps: 8, rpe: 8)
            })]
        )
        let store = TestStore(exercises: [bench], sessions: [lastTime], routines: [routine])
        try await store.save(AthleteProfile(sex: .female, cycleTracking: .naturalCycle))
        let log = CycleDayLog(
            day: CalendarDay(now), symptoms: CycleSymptoms(cramps: cramps), sessionOption: option
        )
        let fixedNow = now
        let model = WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, routines: store,
            cycleLogs: LogStore(log), clock: { fixedNow }
        )
        await model.start(routine)
        return Started(model: model, store: store, routine: routine)
    }

    @Test(arguments: [CycleSessionOption?.none, .keep])
    func keepLeavesTheSessionAsPlanned(option: CycleSessionOption?) async throws {
        let model = try await start(option).model
        let exercise = try #require(model.exercises.first)
        #expect(exercise.workingSets.count == 3)
        #expect(exercise.workingSets.allSatisfy { $0.weightKg != nil })
    }

    @Test func byEffortKeepsTheSetsWithoutLoads() async throws {
        let model = try await start(.byEffort).model
        let exercise = try #require(model.exercises.first)
        #expect(exercise.workingSets.count == 3)
        #expect(exercise.sets.allSatisfy { $0.weightKg == nil && !$0.isWarmUp })
        #expect(exercise.target.sets.allSatisfy { $0.weightKg == nil && $0.targetRPE <= 7 })
        #expect(model.targetSummary(for: exercise).targetLine == "By effort, at most RPE 7")
    }

    @Test func fewerSetsDropsOneAndDoesNotCountForProgression() async throws {
        let started = try await start(.fewerSets)
        let (model, store) = (started.model, started.store)
        let exercise = try #require(model.exercises.first)
        #expect(exercise.workingSets.count == 2)
        #expect(exercise.target.sets.count == 2)
        let index = try #require(model.exercises[0].sets.firstIndex { !$0.isWarmUp })
        model.exercises[0].sets[index].isDone = true
        #expect(await model.finish())
        let sessions = try await store.sessions(from: .distantPast, to: .distantFuture)
        let saved = try #require(sessions.first { $0.startedAt == now })
        #expect(saved.entries.first?.countsForProgression == false)
        let stored = try await store.allRoutines()
        #expect(stored == [started.routine])
    }

    @Test func theChoiceIsIgnoredOnceTheSymptomsAreGone() async throws {
        let model = try await start(.fewerSets, cramps: 0).model
        #expect(model.exercises.first?.workingSets.count == 3)
    }
}
