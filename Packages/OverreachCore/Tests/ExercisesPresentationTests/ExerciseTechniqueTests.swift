import Domain
import ExercisesPresentation
import PresentationKit
import Fixtures
import Testing

@MainActor
struct ExerciseTechniqueTests {
    @Test func compoundAndIsolationHaveDistinctOrderedGuidance() throws {
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let curl = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bicep Curl (Dumbbell)" })
        let compound = try #require(ExerciseTechnique.forExercise(bench))
        let isolation = try #require(ExerciseTechnique.forExercise(curl))
        #expect(compound.cues.count == 7)
        #expect(isolation.cues.map(\.title) == compound.cues.map(\.title))
        #expect(compound.cues.first?.text == "Set your feet and grip the bar evenly.")
        #expect(isolation.cues.first?.text == "Stand tall with a dumbbell at your side.")
        #expect(compound.safety.contains("pain"))
    }

    @Test func onlyUnchangedReviewedDefinitionsShowCues() async throws {
        let reviewed = ExerciseCatalog.builtIn.compactMap { ExerciseTechnique.forExercise($0) }
        #expect(reviewed.count == 6)
        var bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        bench.equipment = .dumbbell
        #expect(ExerciseTechnique.forExercise(bench) == nil)
        bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let store = TestStore(exercises: [bench], sessions: [])
        let list = ExercisesModel(workouts: store, exercises: store, progression: store, routines: store)
        await list.load()
        let editor = try #require(list.editor(for: bench.id))
        #expect(editor.technique != nil)
        editor.draft.equipment = .dumbbell
        #expect(editor.technique == nil)
    }
}
