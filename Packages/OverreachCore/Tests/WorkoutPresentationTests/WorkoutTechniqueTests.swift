import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import WorkoutPresentation

@MainActor
struct WorkoutTechniqueTests {
    @Test func reviewedCuesDoNotChangeTheLiveDraftOrRest() async throws {
        let squat = try #require(ExerciseCatalog.builtIn.first { $0.name == "Squat (Barbell)" })
        let curl = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bicep Curl (Dumbbell)" })
        let custom = Exercise(name: "Custom squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let store = TestStore(exercises: [squat, curl, custom])
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { now })
        model.start()
        for exercise in [squat, curl, custom] { await model.add(exercise) }
        let first = try #require(model.exercises.first)
        model.setDone(true, set: first.sets[0].id, in: first.id)
        model.exercises[0].sets[1].editReps(7)
        let draftID = model.sessionID
        let exercises = model.exercises
        let rest = try #require(model.rest.draft)
        let squatCues = try #require(model.exercises[0].technique)
        let curlCues = try #require(model.exercises[1].technique)
        #expect(squatCues == ExerciseTechnique.forExercise(squat))
        #expect(curlCues == ExerciseTechnique.forExercise(curl))
        #expect(squatCues.cues != curlCues.cues)
        #expect(squatCues.stoppingExplanation.contains("cannot complete another rep"))
        #expect(model.exercises[2].technique == nil)
        #expect(model.sessionID == draftID)
        #expect(model.exercises == exercises)
        #expect(model.rest.draft?.endsAt == rest.endsAt)
        #expect(model.rest.draft?.setID == rest.setID)
    }

    @Test func changedReviewedDefinitionHasNoCues() throws {
        var squat = try #require(ExerciseCatalog.builtIn.first { $0.name == "Squat (Barbell)" })
        squat.equipment = .dumbbell
        #expect(ExerciseTechnique.forExercise(squat) == nil)
    }
}
