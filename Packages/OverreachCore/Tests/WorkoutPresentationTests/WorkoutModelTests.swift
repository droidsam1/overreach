import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
@Suite("WorkoutModel")
struct WorkoutModelTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    private func makeModel(sessions: [StrengthSession] = []) -> (WorkoutModel, TestStore) {
        let store = TestStore(exercises: [bench], sessions: sessions)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        return (model, store)
    }

    @Test func prefillsSetsFromTheConfiguredProgressionTarget() async throws {
        let lastTime = StrengthSession(
            name: "Push",
            startedAt: now.addingTimeInterval(-3 * 86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: [
                WorkoutSet(weightKg: 60, reps: 12, rpe: 8),
                WorkoutSet(weightKg: 60, reps: 12, rpe: 8),
                WorkoutSet(weightKg: 60, reps: 12, rpe: 8),
            ])]
        )
        let (model, store) = makeModel(sessions: [lastTime])
        try await store.save(ProgressionSettings(for: bench), for: bench.id)
        model.start()
        await model.add(bench)

        let sets = model.exercises.first?.workingSets ?? []
        #expect(sets.map(\.weightKg) == [62.5, 62.5, 62.5])  // top of 8–12 reached → +2.5 kg
        #expect(sets.map(\.reps) == [8, 8, 8])
        #expect(sets.allSatisfy { !$0.isDone })
    }

    @Test func finishSavesOnlyCompletedSets() async throws {
        let (model, store) = makeModel()
        model.start(name: "Push A")
        await model.add(bench)
        model.exercises[0].sets[0].weightKg = 50
        model.exercises[0].sets[0].reps = 10
        model.exercises[0].sets[0].isDone = true

        let saved = await model.finish()

        #expect(saved)
        #expect(!model.isSessionActive)
        let sessions = try await store.sessions(from: .distantPast, to: .distantFuture)
        #expect(sessions.count == 1)
        #expect(sessions.first?.name == "Push A")
        #expect(sessions.first?.entries.first?.sets.count == 1)
        #expect(sessions.first?.entries.first?.sets.first?.weightKg == 50)
    }

    @Test func discardOrEmptySessionSavesNothing() async throws {
        let (model, store) = makeModel()
        model.start()
        await model.add(bench)
        #expect(await model.finish())  // no set marked done
        model.start()
        model.discard()

        let sessions = try await store.sessions(from: .distantPast, to: .distantFuture)
        #expect(sessions.isEmpty)
        #expect(!model.isSessionActive)
    }

    @Test func addSetCopiesTheLastSet() async {
        let (model, _) = makeModel()
        model.start()
        await model.add(bench)
        let exerciseID = model.exercises[0].id
        model.exercises[0].sets[2].weightKg = 40
        model.addSet(to: exerciseID)
        #expect(model.exercises[0].sets.count == 4)
        #expect(model.exercises[0].sets[3].weightKg == 40)
    }

    @Test func exercisesCanBeReorderedWithoutLosingTheirSets() async {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let row = Exercise(name: "Row", primaryMuscles: [.back], equipment: .barbell)
        let store = TestStore(exercises: [bench, squat, row])
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        model.start()
        for exercise in [bench, squat, row] { await model.add(exercise) }
        model.exercises[0].sets[0].weightKg = 42
        let ids = model.exercises.map(\.id)

        model.moveExercises(from: [0], to: 3)  // a drag of bench to the end
        #expect(model.exercises.map(\.id) == [ids[1], ids[2], ids[0]])
        #expect(model.exercises[2].sets[0].weightKg == 42)

        #expect(!model.canMoveExercise(ids[1], by: -1))
        #expect(model.canMoveExercise(ids[1], by: 1))
        model.moveExercise(ids[1], by: 1)
        #expect(model.exercises.map(\.id) == [ids[2], ids[1], ids[0]])
        model.moveExercise(ids[0], by: -1)
        #expect(model.exercises.map(\.id) == [ids[2], ids[0], ids[1]])
        model.moveExercise(ids[2], by: -1)  // already first: no change
        #expect(model.exercises.map(\.id) == [ids[2], ids[0], ids[1]])
    }

    @Test func anExerciseDroppedAtAPositionEndsThere() async {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let row = Exercise(name: "Row", primaryMuscles: [.back], equipment: .barbell)
        let store = TestStore(exercises: [bench, squat, row])
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        model.start()
        for exercise in [bench, squat, row] { await model.add(exercise) }
        model.exercises[0].sets[0].weightKg = 42
        let ids = model.exercises.map(\.id)

        model.moveExercise(ids[0], toIndex: 2)
        #expect(model.exercises.map(\.id) == [ids[1], ids[2], ids[0]])
        #expect(model.exercises[2].sets[0].weightKg == 42)
        model.moveExercise(ids[0], toIndex: 0)
        #expect(model.exercises.map(\.id) == [ids[0], ids[1], ids[2]])
        model.moveExercise(ids[1], toIndex: 1)  // already there
        model.moveExercise(ids[1], toIndex: 7)  // outside the session
        #expect(model.exercises.map(\.id) == [ids[0], ids[1], ids[2]])
        #expect(model.exercises[0].collapsedSummary == "Sets: \(model.exercises[0].workingSets.count)")
    }
}

@MainActor
@Suite("WorkoutModel focus")
struct WorkoutModelFocusTests {
    @Test func sessionFocusPicksTheDefaultSchemeAndRest() async throws {
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let store = TestStore(exercises: [bench])
        let model = WorkoutModel(workouts: store, exercises: store, progression: store)
        model.start()
        await model.setSessionFocus(.strength)
        await model.add(bench)

        let exercise = model.exercises.first
        #expect(exercise?.focus == .strength)
        #expect(exercise?.isFocusInferred == false)
        #expect(exercise?.sets.count == 4)  // strength default: 4 × 4 @ RPE 8
        #expect(exercise?.sets.first?.reps == 4)
        #expect((exercise?.restSeconds.lowerBound ?? 0) >= 180)

        await model.setSessionFocus(.hypertrophy)
        #expect(model.exercises.first?.sets.count == 3)
        #expect(model.exercises.first?.focus == .hypertrophy)
    }
}
