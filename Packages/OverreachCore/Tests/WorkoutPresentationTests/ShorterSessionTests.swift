import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class ShortSessionDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
@Suite("Shorter session preview and recovery")
struct ShorterSessionTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
    private let curl = Exercise(name: "Curl", primaryMuscles: [.biceps], equipment: .dumbbell)

    private struct Fixture {
        let model: WorkoutModel
        let store: TestStore
        let draft: ShortSessionDraftStore
        let routine: Routine
    }

    private func fixture(cap: Double? = nil) async -> Fixture {
        let store = TestStore(exercises: [bench, curl])
        let draft = ShortSessionDraftStore()
        let date = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store,
                                 draftStore: draft, clock: { date })
        let routine = Routine(name: "Upper", exerciseIDs: [bench.id, curl.id], prescriptions: [
            RoutinePrescription(exerciseID: bench.id, scheme: .linearLoad(sets: 6, reps: 8, targetRPE: 8),
                                restSeconds: 144),
            RoutinePrescription(exerciseID: curl.id, scheme: .linearLoad(sets: 6, reps: 10, targetRPE: 8),
                                restSeconds: 144),
        ])
        await model.start(routine, rotationRPECap: cap)
        return Fixture(model: model, store: store, draft: draft, routine: routine)
    }

    @Test func shorterPreviewUsesTheSameExerciseRestAsTheTimer() async {
        let compound = Exercise(name: "Compound", primaryMuscles: [.chest], progressionProfile: .compound)
        let store = TestStore(exercises: [compound])
        let date = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { date })
        let routine = Routine(name: "Upper", exerciseIDs: [compound.id], prescriptions: [
            .init(exerciseID: compound.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
        ])
        await model.start(routine)
        let preview = model.shorterSessionPreview(minutes: 5, protected: [model.exercises[0].id], allowOmission: false)
        #expect(preview.rows[0].time == "Estimated minutes: 6 to 3")
        #expect(preview.canApply)
    }

    @Test func declineAndMissingPrioritiesDoNotChangeTheSession() async {
        let setup = await fixture()
        let model = setup.model
        let routine = setup.routine
        let original = model.exercises
        let missing = model.shorterSessionPreview(minutes: 20, protected: [], allowOmission: true)
        #expect(!missing.canApply)
        #expect(!model.applyShorterSession(missing))
        let preview = model.shorterSessionPreview(minutes: 20, protected: [original[0].id], allowOmission: true)
        #expect(preview.canApply)
        #expect(preview.rows.count == 2)
        #expect(preview.rows[1].sets == "Working sets: 6 to 2")
        #expect(model.exercises == original)
        #expect(model.sessionRoutine == routine)
        #expect(!model.canUndoShortening)
    }

    @Test func completionOverridesAndWarmUpsSurviveApplyRestoreAndUndo() async throws {
        let setup = await fixture()
        let model = setup.model
        let store = setup.store
        let draft = setup.draft
        let routine = setup.routine
        let first = model.exercises[0].id
        model.exercises[1].sets[5].editReps(13)
        model.exercises[1].sets.insert(DraftSet(weightKg: 5, reps: 10, isWarmUp: true), at: 0)
        let completed = model.exercises[0].sets[0].id
        model.setDone(true, set: completed, in: first)
        let original = model.exercises
        let preview = model.shorterSessionPreview(minutes: 25, protected: [first], allowOmission: true)
        #expect(model.applyShorterSession(preview))
        #expect(!model.applyShorterSession(preview))
        #expect(model.exercises[0] == original[0])
        #expect(model.exercises[1].sets.contains { $0.id == original[1].sets[6].id && $0.reps == 13 })
        #expect(model.exercises[1].sets.contains { $0.isWarmUp })
        let date = now
        let restored = WorkoutModel(workouts: store, exercises: store, progression: store,
                                    draftStore: draft, clock: { date })
        await restored.resumeSavedWorkout()
        #expect(restored.exercises == model.exercises)
        #expect(restored.canUndoShortening)
        #expect(restored.sessionRoutine == routine)
        let surviving = try #require(restored.exercises[1].workingSets.first)
        restored.exercises[1].sets[1].editWeight(11)
        restored.setDone(true, set: surviving.id, in: restored.exercises[1].id)
        restored.undoShorterSession()
        #expect(!restored.canUndoShortening)
        #expect(restored.exercises.map { $0.sets.map(\.id) } == original.map { $0.sets.map(\.id) })
        let kept = try #require(restored.exercises[1].sets.first { $0.id == surviving.id })
        #expect(kept.isDone)
        #expect(kept.weightKg == 11)
        let undone = restored.exercises
        restored.undoShorterSession()
        #expect(restored.exercises == undone)
    }

    @Test func undoKeepsLaterManualRemovalAndTimedEdits() async throws {
        let model = await fixture().model
        let first = model.exercises[0].id
        model.exercises[1].sets[5].durationSeconds = 60
        let timed = model.exercises[1].sets[5].id
        let preview = model.shorterSessionPreview(minutes: 20, protected: [first], allowOmission: true)
        #expect(model.applyShorterSession(preview))
        #expect(model.exercises[1].sets.contains { $0.id == timed })
        let removedLater = model.exercises[0].sets.removeFirst().id
        model.undoShorterSession()
        #expect(!model.exercises[0].sets.contains { $0.id == removedLater })
        #expect(model.exercises[1].sets.first { $0.id == timed }?.durationSeconds == 60)
    }

    @Test func undoRestoresTheFirstSessionProgressionOffer() async throws {
        let history = StrengthSession(name: "Upper", startedAt: now.addingTimeInterval(-86_400), entries: [
            ExerciseEntry(exerciseID: bench.id, sets: (0..<4).map { _ in WorkoutSet(weightKg: 100, reps: 8, rpe: 8) })
        ])
        let store = TestStore(exercises: [bench], sessions: [history])
        let date = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { date })
        model.start()
        await model.add(bench)
        let original = model.exercises
        let offer = try #require(original[0].progressionOffer)
        let preview = model.shorterSessionPreview(minutes: 8, protected: [original[0].id], allowOmission: false)
        #expect(model.applyShorterSession(preview))
        #expect(model.exercises[0].progressionOffer == nil)
        model.undoShorterSession()
        #expect(model.exercises[0].progressionOffer == offer)
        #expect(model.exercises == original)
    }

    @Test func stalePreviewCannotOverwriteEditedRows() async {
        let model = await fixture().model
        let preview = model.shorterSessionPreview(minutes: 20, protected: [model.exercises[0].id], allowOmission: true)
        model.exercises[0].sets[0].editWeight(40)
        #expect(!model.applyShorterSession(preview))
        #expect(!model.canUndoShortening)
    }

    @Test func recoveryCapRemainsAndReducedTargetsDoNotCreateMissedTargetSignals() async throws {
        let setup = await fixture(cap: 6)
        let model = setup.model
        let store = setup.store
        let before = model.exercises
        let preview = model.shorterSessionPreview(minutes: 20, protected: [before[0].id], allowOmission: true)
        #expect(model.applyShorterSession(preview))
        await model.refreshTargets()
        #expect(model.exercises[1].workingSets.count < before[1].workingSets.count)
        for exercise in model.exercises {
            #expect(exercise.target.sets.allSatisfy { $0.targetRPE <= 6 })
            for set in exercise.sets { model.setDone(true, set: set.id, in: exercise.id) }
        }
        #expect(await model.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.rotationCap?.maximumRPE == 6)
        #expect(saved.entries.allSatisfy { !$0.countsForProgression })
        #expect(saved.entries.last?.recordedStrengthTarget?.isReducedDay == true)
        #expect(model.summary?.rows.allSatisfy { $0.outcome != .below } == true)
    }

    @Test func shorterWorkAloneIsNotRecoveryAndOnlyChangedExercisesLoseProgression() async throws {
        let setup = await fixture()
        let model = setup.model
        let store = setup.store
        let before = model.exercises
        let preview = model.shorterSessionPreview(minutes: 20, protected: [before[0].id], allowOmission: true)
        #expect(model.applyShorterSession(preview))
        for exercise in model.exercises {
            for set in exercise.sets { model.setDone(true, set: set.id, in: exercise.id) }
        }
        #expect(await model.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.rotationCap == nil)
        #expect(saved.entries[0].countsForProgression)
        #expect(!saved.entries[1].countsForProgression)
    }

    @Test func oldDraftWithoutUndoFieldStillLoads() async throws {
        let setup = await fixture()
        let model = setup.model
        let draft = setup.draft
        let data = try #require(draft.data)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "setsBeforeShortening")
        let decoded = try JSONDecoder().decode(WorkoutDraft.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.setsBeforeShortening == nil)
        #expect(decoded.exercises == model.exercises)
    }
}
