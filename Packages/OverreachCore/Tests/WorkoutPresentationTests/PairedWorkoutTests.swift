import Domain

import Fixtures

import Foundation

import Testing

import WorkoutPresentation

@MainActor
private final class PairDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}
private final class PairClock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_790_000_000)
}
@MainActor
@Suite("Paired workout flow")
struct PairedWorkoutTests {
    private let firstExercise = Exercise(name: "Curl", primaryMuscles: [.biceps], progressionProfile: .isolation)
    private let secondExercise = Exercise(name: "Extension", primaryMuscles: [.triceps], progressionProfile: .isolation)

    private var routine: Routine {
        Routine(
            id: firstExercise.id, name: "Arms", exerciseIDs: [firstExercise.id, secondExercise.id],
            prescriptions: [
                .init(
                    exerciseID: firstExercise.id, scheme: .linearLoad(sets: 3, reps: 10, targetRPE: 8), restSeconds: 180
                ),
                .init(
                    exerciseID: secondExercise.id, scheme: .linearLoad(sets: 2, reps: 12, targetRPE: 8),
                    restSeconds: 120),
            ])
    }

    private func model(_ store: TestStore, _ draft: PairDraftStore, _ clock: PairClock) -> WorkoutModel {
        WorkoutModel(workouts: store, exercises: store, progression: store, draftStore: draft, clock: { clock.now })
    }

    @Test func explicitOverrideProtectsRecoveryAndRestoresRoundSkipUndoAndCompletedValues() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = model(store, draft, clock)
        await workout.start(routine)
        let choice = try #require(workout.pairChoices.first)
        workout.pair(choice, confirmed: false)
        #expect(workout.pairs.isEmpty)
        workout.pair(choice, confirmed: true)
        var pair = try #require(workout.pairs.first)
        #expect(pair.firstRecoverySeconds == 180)
        #expect(pair.secondRecoverySeconds == 120)
        pair.roundSeconds = 15
        pair.transitionSeconds = 10
        workout.updatePair(pair)
        let first = try #require(workout.nextPairedSet(pair.id))
        #expect(first.title == "Round 1: Curl")
        workout.exercises[0].sets[0].editWeight(12)
        workout.setDone(true, set: first.setID, in: first.exerciseID)
        #expect(workout.rest.state(at: clock.now)?.remaining == "0:10")
        #expect(workout.nextSetAdjustment(for: first.exerciseID) == nil)
        clock.now.addTimeInterval(30)
        let second = try #require(workout.nextPairedSet(pair.id))
        #expect(second.title == "Round 1: Extension")
        workout.setDone(true, set: second.setID, in: second.exerciseID)
        #expect(workout.rest.state(at: clock.now)?.remaining == "2:30")
        clock.now.addTimeInterval(30)
        let resumed = model(store, draft, clock)
        await resumed.resumeSavedWorkout()
        #expect(resumed.pairs == [pair])
        #expect(resumed.rest.state(at: clock.now)?.remaining == "2:00")
        #expect(resumed.exercises[0].workingSets[0].weightKg == 12)
        #expect(resumed.exercises[0].workingSets[0].isDone)
        #expect(resumed.nextPairedSet(pair.id)?.title == "Round 2: Curl")
        resumed.skipPairedSet(pair.id)
        #expect(resumed.nextPairedSet(pair.id)?.title == "Round 2: Extension")
        let skipped = model(store, draft, clock)
        await skipped.resumeSavedWorkout()
        #expect(skipped.nextPairedSet(pair.id)?.title == "Round 2: Extension")
        skipped.undoPairSkips(pair.id)
        #expect(skipped.nextPairedSet(pair.id)?.title == "Round 2: Curl")
        skipped.setDone(false, set: first.setID, in: first.exerciseID)
        #expect(skipped.nextPairedSet(pair.id)?.title == "Round 1: Curl")
        skipped.setDone(true, set: first.setID, in: first.exerciseID)
        await complete(skipped, pair: pair, store: store, clock: clock)
    }

    private func complete(_ skipped: WorkoutModel, pair: ExercisePair, store: TestStore, clock: PairClock) async {
        while let next = skipped.nextPairedSet(pair.id) {
            skipped.setDone(true, set: next.setID, in: next.exerciseID)
        }
        #expect(skipped.exercises.allSatisfy { $0.isComplete })
        #expect(await skipped.finish())
        let saved = await store.sessions(from: clock.now.addingTimeInterval(-120), to: clock.now).first
        #expect(saved?.entries.map { $0.sets.count } == [3, 2])
        #expect(saved?.pairs == [pair])
        #expect(saved?.sessionRPE == nil)
    }

    @Test func warmUpsStaySerialAndEquipmentFallbackPreservesAllValues() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = model(store, draft, clock)
        await workout.start(routine)
        workout.pair(try #require(workout.pairChoices.first), confirmed: true)
        let pair = try #require(workout.pairs.first)
        let aID = workout.exercises[0].id
        workout.addWarmUp(to: aID)
        let warm = try #require(workout.nextPairedSet(pair.id))
        #expect(warm.title == "Warm-up: Curl")
        workout.setDone(true, set: warm.setID, in: warm.exerciseID)
        #expect(!workout.rest.isActive)
        let next = try #require(workout.nextPairedSet(pair.id))
        workout.setDone(true, set: next.setID, in: next.exerciseID)
        workout.exercises[1].sets[0].editReps(11)
        workout.unpair(pair.id)
        #expect(workout.pairs.isEmpty)
        #expect(!workout.rest.isActive)
        #expect(workout.exercises[0].workingSets[0].isDone)
        #expect(workout.exercises[1].workingSets[0].reps == 11)
        let bID = workout.exercises[1].id
        workout.setDone(true, set: workout.exercises[1].workingSets[0].id, in: bID)
        #expect(workout.rest.state(at: clock.now)?.remaining == "2:00")
    }

    @Test func routineEditorPersistsPairsAndMovingApartBreaksOnlyThePair() async throws {
        let thirdExercise = Exercise(name: "Calf Raise", primaryMuscles: [.calves], progressionProfile: .isolation)
        let store = TestStore(exercises: [firstExercise, secondExercise, thirdExercise], routines: [routine])
        let list = RoutinesModel(routines: store, exercises: store)
        await list.load()
        let editor = try #require(list.editor(for: routine.id))
        editor.pair(try #require(editor.pairChoices.first), confirmed: true)
        #expect(editor.pairRows.count == 1)
        #expect(await editor.save())
        let saved = try #require(await store.allRoutines().first)
        #expect(saved.pairs.count == 1)
        let reopened = try #require(list.editor(for: saved.id))
        reopened.addExercise(id: thirdExercise.id)
        reopened.moveExercises(from: [2], to: 1)
        #expect(reopened.pairs.isEmpty)
        #expect(await reopened.save())
        #expect(await store.allRoutines().first?.prescriptions == routine.prescriptions)
    }

    @Test func oldSerialDraftLoadsButFutureAndMalformedPairDraftsAreRefused() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = model(store, draft, clock)
        await workout.start(routine)
        let data = try #require(draft.data)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["version"] = 1
        object.removeValue(forKey: "pairs")
        draft.data = try JSONSerialization.data(withJSONObject: object)
        let old = model(store, draft, clock)
        await old.resumeSavedWorkout()
        #expect(old.isSessionActive)
        #expect(old.pairs.isEmpty)
        #expect(old.exercises.count == 2)
        object["version"] = 99
        draft.data = try JSONSerialization.data(withJSONObject: object)
        #expect(!model(store, draft, clock).canResumeWorkout)
        object["version"] = 2
        object["pairs"] = [["id": UUID().uuidString]]
        draft.data = try JSONSerialization.data(withJSONObject: object)
        #expect(!model(store, draft, clock).canResumeWorkout)
    }

    @Test func newlyDeclaredPriorityAndStrengthFocusBreakPairsWithAnExplanation() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = WorkoutModel(workouts: store, exercises: store, progression: store,
                                   profiles: store, draftStore: draft, clock: { clock.now })
        await workout.start(routine)
        workout.pair(try #require(workout.pairChoices.first), confirmed: true)
        let first = workout.exercises[0]
        workout.setDone(true, set: first.workingSets[0].id, in: first.id)
        try await store.save(AthleteProfile(goal: TrainingGoal(kind: .strength, priorityLifts: [firstExercise.id])))
        await workout.applySettingsChanges()
        #expect(workout.pairs.isEmpty)
        #expect(workout.pairNotice != nil)
        #expect(workout.exercises[0].workingSets[0].isDone)
        try await store.save(AthleteProfile())
        await workout.applySettingsChanges()
        workout.pair(try #require(workout.pairChoices.first), confirmed: true)
        await workout.setFocus(.strength, of: first.id)
        #expect(workout.pairs.isEmpty)
        #expect(workout.pairNotice != nil)
        #expect(workout.exercises[0].workingSets[0].isDone)
    }

    @Test func removingPartnerOrPendingSetCannotLeaveAStalePairTimer() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = model(store, draft, clock)
        await workout.start(routine)
        workout.pair(try #require(workout.pairChoices.first), confirmed: true)
        let pair = try #require(workout.pairs.first)
        let first = try #require(workout.nextPairedSet(pair.id))
        workout.setDone(true, set: first.setID, in: first.exerciseID)
        let partner = workout.exercises[1]
        #expect(workout.rest.isActive)
        workout.removeSet(partner.workingSets[0].id, from: partner.id)
        #expect(workout.nextPairedSet(pair.id)?.title == "Round 1: Extension")
        workout.removeExercise(partner.id)
        #expect(workout.pairs.isEmpty)
        #expect(!workout.rest.isActive)
        #expect(workout.exercises[0].workingSets[0].isDone)
    }

    @Test func shorteningUsesPairTimingRejectsStalePairEditsAndRestoresRounds() async throws {
        let store = TestStore(exercises: [firstExercise, secondExercise])
        let draft = PairDraftStore(), clock = PairClock()
        let workout = model(store, draft, clock)
        await workout.start(routine)
        workout.pair(try #require(workout.pairChoices.first), confirmed: true)
        var pair = try #require(workout.pairs.first)
        let preview = workout.shorterSessionPreview(
            minutes: 9, protected: [workout.exercises[0].id], allowOmission: false)
        #expect(preview.canApply)
        #expect(preview.time == "Estimated remaining minutes: 10 to 9")
        pair.transitionSeconds = 45
        workout.updatePair(pair)
        #expect(!workout.applyShorterSession(preview))
        let current = workout.shorterSessionPreview(
            minutes: 9, protected: [workout.exercises[0].id], allowOmission: false)
        #expect(workout.applyShorterSession(current))
        #expect(workout.pairs == [pair])
        #expect(workout.exercises[1].workingSets.count == 1)
        workout.undoShorterSession()
        #expect(workout.exercises[1].workingSets.count == 2)
        #expect(workout.pairs == [pair])
        #expect(workout.nextPairedSet(pair.id)?.title == "Round 1: Curl")
    }
}
