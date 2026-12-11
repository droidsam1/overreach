import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
@Suite("Routine order review")
struct RoutineOrderReviewTests {
    let triceps = Exercise(name: "Triceps", primaryMuscles: [.triceps], equipment: .cable)
    let bench = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)

    struct Context {
        let model: RoutinesModel
        let store: TestStore
        let routine: Routine
    }

    func setup() async throws -> Context {
        let routine = Routine(name: "Push", exerciseIDs: [triceps.id, bench.id])
        let store = TestStore(exercises: [triceps, bench], routines: [routine])
        try await store.save(AthleteProfile(goal: TrainingGoal(kind: .strength, priorityLifts: [bench.id])))
        let model = RoutinesModel(routines: store, exercises: store, profiles: store)
        await model.load()
        return Context(model: model, store: store, routine: routine)
    }

    @Test func reviewDeclineApplyAndSave() async throws {
        let context = try await setup()
        let (model, store) = (context.model, context.store)
        let routine = context.routine
        let editor = try #require(model.editor(for: routine.id))
        await editor.reviewOrder()
        #expect(editor.orderProposal == nil) // Power/skill/personal order is protected by default.
        editor.earlierWorkCanMove = true
        await editor.reviewOrder()
        #expect(editor.orderReason?.contains("Bench") == true)
        #expect(editor.proposedOrderRows.map(\.id) == [bench.id, triceps.id])
        editor.declineOrder()
        #expect(editor.exerciseIDs == routine.exerciseIDs)
        #expect(try await store.allRoutines() == [routine])
        editor.earlierWorkCanMove = true
        await editor.reviewOrder()
        editor.applyOrder()
        #expect(editor.exerciseIDs == [bench.id, triceps.id])
        #expect(try await store.allRoutines() == [routine])
        #expect(await editor.save())
        #expect(try await store.allRoutines().first?.exerciseIDs == [bench.id, triceps.id])
    }

    @Test func staleRoutineCannotBeOverwrittenByAppliedPreview() async throws {
        let context = try await setup()
        let (model, store) = (context.model, context.store)
        let routine = context.routine
        let editor = try #require(model.editor(for: routine.id))
        editor.earlierWorkCanMove = true
        await editor.reviewOrder()
        editor.applyOrder()
        var changed = routine
        changed.name = "Changed elsewhere"
        try await store.save(changed)
        #expect(await editor.save() == false)
        #expect(editor.orderMessage?.contains("Reopen") == true)
        #expect(try await store.allRoutines() == [changed])
    }

    @Test func manualOrderAndChangedDraftInvalidatePreview() async throws {
        let context = try await setup()
        let (model, routine) = (context.model, context.routine)
        let editor = try #require(model.editor(for: routine.id))
        editor.earlierWorkCanMove = true
        await editor.reviewOrder()
        editor.name = "Renamed"
        editor.applyOrder()
        #expect(editor.exerciseIDs == routine.exerciseIDs)
        await editor.reviewOrder()
        editor.moveExercises(from: [1], to: 0)
        #expect(editor.orderProposal == nil)
        #expect(!editor.earlierWorkCanMove)
    }
}
