import Domain
import Fixtures
import Testing
import WorkoutPresentation

@MainActor
@Suite("Workout performance sets")
struct PerformanceWorkoutTests {
    @Test func aHoldSavesSecondsAndUsesThemInTheNextWorkout() async throws {
        let plank = try #require(ExerciseCatalog.builtIn.first { $0.name == "Plank" })
        let store = TestStore(exercises: [plank])
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store)
        workout.start()
        await workout.add(plank)
        #expect(workout.exercises.first?.usesDuration == true)
        let exerciseIndex = try #require(workout.exercises.indices.first)
        let sets = workout.exercises[exerciseIndex].sets
        #expect(sets.map(\.durationSeconds) == [20, 20, 20])
        for index in sets.indices {
            workout.exercises[exerciseIndex].sets[index].durationSeconds = 25
            workout.exercises[exerciseIndex].sets[index].rpe = 7
            workout.exercises[exerciseIndex].sets[index].isDone = true
        }
        #expect(await workout.finish())
        let sessions = try await store.sessions(from: .distantPast, to: .distantFuture)
        let saved = try #require(sessions.first?.entries.first?.sets.first)
        #expect(saved.durationSeconds == 25)
        #expect(saved.reps == nil)
        workout.start()
        await workout.add(plank)
        #expect(workout.exercises.first?.sets.map(\.durationSeconds) == [30, 30, 30])
    }
}
