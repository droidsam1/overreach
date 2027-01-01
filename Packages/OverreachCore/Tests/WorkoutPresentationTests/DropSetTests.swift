import Analytics
import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class DropDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
struct DropSetTests {
    @Test func optionalDropSurvivesResumeAndDoesNotAdvanceStraightSets() async throws {
        let exercise = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bicep Curl (Cable)" })
        let store = TestStore(exercises: [exercise])
        let draft = DropDraftStore()
        func model() -> WorkoutModel {
            WorkoutModel(workouts: store, exercises: store, progression: store, draftStore: draft)
        }
        let workout = model()
        workout.start()
        await workout.add(exercise)
        let entry = try #require(workout.exercises.first)
        let first = try #require(entry.workingSets.first)
        #expect(workout.dropSetHelp(for: entry.id, setID: first.id)?.canMark == false)
        workout.setDone(true, set: first.id, in: entry.id)
        if let second = entry.workingSets.dropFirst().first {
            #expect(workout.dropSetHelp(for: entry.id, setID: second.id)?.canMark == false)
            workout.markDropSet(true, setID: second.id, exerciseID: entry.id)
            #expect(workout.exercises[0].sets.first { $0.id == second.id }?.isDropSet != true)
        }
        workout.addSet(to: entry.id)
        let extra = try #require(workout.exercises.first?.workingSets.last)
        #expect(workout.dropSetHelp(for: entry.id, setID: extra.id)?.canMark == true)
        workout.markDropSet(true, setID: extra.id, exerciseID: entry.id)
        workout.setDone(true, set: extra.id, in: entry.id)
        let resumed = model()
        await resumed.load()
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises.first?.sets.first { $0.id == extra.id }?.isDropSet == true)
        #expect(await resumed.finish())
        let session = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        let sets = try #require(session.entries.first?.sets)
        #expect(sets.filter(\.isWorking).count == 2)
        #expect(sets.filter { $0.kind == .dropSet }.count == 1)
        #expect(ExerciseExposure.history(of: exercise.id, in: [session]).first?.sets.count == 1)
        #expect(ExposureIndex(sessions: [session]).progressionExposures(of: exercise.id).first?.sets.count == 1)
    }

    @Test func restrictedAndUnknownExercisesCannotOfferDropSets() throws {
        let known = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bicep Curl (Cable)" })
        let custom = Exercise(name: known.name, primaryMuscles: [.biceps], equipment: .cable,
                              isCustom: true, progressionProfile: .isolation)
        #expect(DropSetHelp.forExercise(known, restricted: false).canMark)
        #expect(!DropSetHelp.forExercise(known, restricted: true).canMark)
        #expect(!DropSetHelp.forExercise(custom, restricted: false).canMark)
    }
}
