import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import WorkoutPresentation

@MainActor
private final class DraftStore: WorkoutDraftStore {
    var data: Data?
    var refusesWrites = false
    var refusesRemoval = false

    func readDraft() -> Data? { data }

    func writeDraft(_ data: Data?) throws {
        if refusesWrites || (data == nil && refusesRemoval) { throw DraftFailure.unavailable }
        self.data = data
    }
}

private enum DraftFailure: Error {
    case unavailable
}

private actor FailingWorkoutRepository: WorkoutRepository {
    var refusesSave = true
    private var saved: [StrengthSession] = []

    func allowSaving() { refusesSave = false }

    func sessions(from start: Date, to end: Date) -> [StrengthSession] {
        saved.filter { (start...end).contains($0.startedAt) }
    }

    func save(_ session: StrengthSession) throws {
        if refusesSave { throw DraftFailure.unavailable }
        saved.append(session)
    }

    func deleteSession(id: UUID) {
        saved.removeAll { $0.id == id }
    }
}

@MainActor
@Suite("Workout draft recovery")
struct WorkoutDraftTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    private func model(
        store: TestStore, draft: DraftStore, at date: Date, workouts: (any WorkoutRepository)? = nil,
        alerts: (any RestAlertScheduler)? = nil
    ) -> WorkoutModel {
        WorkoutModel(
            workouts: workouts ?? store, exercises: store, progression: store, restAlerts: alerts,
            draftStore: draft, clock: { date }
        )
    }

    @Test func executionStandardSurvivesDraftRecoveryAndSave() async throws {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        let prescription = RoutinePrescription(
            exerciseID: bench.id, scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 7)
        )
        await first.start(Routine(name: "Push", exerciseIDs: [bench.id], prescriptions: [prescription]))
        let exercise = try #require(first.exercises.first)
        let set = try #require(exercise.workingSets.first)
        first.exercises[0].sets[0].differentExecutionStandard = true
        first.setDone(true, set: set.id, in: exercise.id)
        let resumed = model(store: store, draft: draft, at: now)
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises[0].sets[0].differentExecutionStandard == true)
        #expect(await resumed.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.entries[0].sets[0].differentExecutionStandard == true)
    }

    @Test func hardSetAdjustsOnlyTheNextRowAndSavesBothTargetsAfterResuming() async throws {
        let previous = StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: (0..<3).map { _ in
                WorkoutSet(weightKg: 25, reps: 8, rpe: 8)
            })]
        )
        let store = TestStore(exercises: [bench], sessions: [previous])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        let prescription = RoutinePrescription(
            exerciseID: bench.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 7)
        )
        await first.start(Routine(name: "Push", exerciseIDs: [bench.id], prescriptions: [prescription]))
        let exercise = try #require(first.exercises.first)
        let rows = exercise.workingSets
        #expect(rows.map(\.weightKg) == [25, 25, 25])

        first.setDone(true, set: rows[0].id, in: exercise.id)
        #expect(first.nextSetAdjustment(for: exercise.id) == nil)
        first.setEffort(10, for: rows[0].id, in: exercise.id)
        let offer = try #require(first.nextSetAdjustment(for: exercise.id))
        #expect(offer.canApply)
        #expect(offer.setID == rows[1].id)
        first.applyNextSetAdjustment(offer, to: exercise.id)
        #expect(first.exercises[0].workingSets.map(\.weightKg) == [25, 22.5, 25])

        let resumed = model(store: store, draft: draft, at: now)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        let applied = try #require(resumed.nextSetAdjustment(for: exercise.id))
        #expect(applied.isApplied)
        resumed.setDone(true, set: rows[1].id, in: exercise.id)
        resumed.setDone(true, set: rows[2].id, in: exercise.id)
        #expect(await resumed.finish())
        #expect(resumed.summary?.rows.first?.outcome == .onTarget)
        let saved = try #require(await store.sessions(from: now, to: now).first?.entries.first)
        let target = try #require(saved.recordedStrengthTarget)
        #expect(target.startingSets?.map(\.weightKg) == [25, 25, 25])
        #expect(target.sets.map(\.weightKg) == [25, 22.5, 25])
        #expect(target.performedSetIDs?[1] == rows[1].id)
        let restored = try BackupCodec.decode(BackupCodec.encode(BackupDocument(createdAt: now, sessions: [
            StrengthSession(name: "Push", startedAt: now, entries: [saved])
        ])))
        #expect(restored.sessions.first?.entries.first?.recordedStrengthTarget == target)
    }

    @Test func automaticReductionOnlyTouchesTheNextSetAndUndoSurvivesRelaunch() async throws {
        let fixture = await pilotWorkout()
        let first = fixture.workout
        let exercise = try #require(first.exercises.first)
        let sets = exercise.workingSets
        #expect(!first.autoAdjustPendingSets)
        first.autoAdjustPendingSets = true
        first.setEffort(10, for: sets[0].id, in: exercise.id)
        first.setDone(true, set: sets[0].id, in: exercise.id)
        #expect(first.exercises[0].workingSets.map(\.weightKg) == [100, 90, 100, 100])

        let resumed = model(store: fixture.store, draft: fixture.draft, at: now)
        await resumed.resumeSavedWorkout()
        #expect(resumed.autoAdjustPendingSets)
        let applied = try #require(resumed.nextSetAdjustment(for: exercise.id))
        #expect(applied.isApplied)
        #expect(applied.canApplyToMatchingSets)
        resumed.undoNextSetAdjustment(applied, in: exercise.id)
        resumed.setEffort(10, for: sets[0].id, in: exercise.id)
        #expect(resumed.nextSetAdjustment(for: exercise.id) == nil)
        #expect(resumed.exercises[0].workingSets.map(\.weightKg) == [100, 100, 100, 100])
        #expect(await resumed.finish())
        #expect(resumed.adjustmentPilotResults == [
            "Reductions · Overridden 1/1 · In effort band 0/0 · RPE 10 0/0 · Missed reps 0/0"
        ])
        resumed.start()
        #expect(!resumed.autoAdjustPendingSets)
    }

    @Test func bulkAdjustmentLeavesPendingDropSetAlone() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        let third = try #require(exercise.sets.firstIndex { $0.id == sets[2].id })
        workout.exercises[0].sets[third].isDropSet = true
        workout.setDone(true, set: sets[0].id, in: exercise.id)
        workout.setEffort(10, for: sets[0].id, in: exercise.id)
        let proposal = try #require(workout.nextSetAdjustment(for: exercise.id))
        workout.applyNextSetAdjustment(proposal, to: exercise.id, matching: true)
        #expect(workout.exercises[0].workingSets.map(\.weightKg) == [100, 90, 100, 90])
    }

    @Test func bulkApplySkipsManuallyChosenSetsAndOffersUndoForEachChangedRow() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        let third = try #require(exercise.sets.firstIndex { $0.id == sets[2].id })
        workout.exercises[0].sets[third].editWeight(97.5)
        workout.exercises[0].sets[third].editWeight(100)
        workout.setDone(true, set: sets[0].id, in: exercise.id)
        workout.setEffort(10, for: sets[0].id, in: exercise.id)
        let proposal = try #require(workout.nextSetAdjustment(for: exercise.id))
        #expect(proposal.canApplyToMatchingSets)
        workout.applyNextSetAdjustment(proposal, to: exercise.id, matching: true)
        #expect(workout.exercises[0].workingSets.map(\.weightKg) == [100, 90, 100, 90])

        let later = try #require(workout.appliedNextSetAdjustment(for: sets[3].id, in: exercise.id))
        workout.undoNextSetAdjustment(later, in: exercise.id)
        #expect(workout.exercises[0].workingSets.map(\.weightKg) == [100, 90, 100, 100])
    }

    @Test func pilotComparesIncreaseOutcomesWithExplicitEffortAndMissedReps() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        workout.autoAdjustPendingSets = true
        for set in sets.prefix(2) {
            workout.setDone(true, set: set.id, in: exercise.id)
            workout.setEffort(6, for: set.id, in: exercise.id)
        }
        let third = try #require(exercise.sets.firstIndex { $0.id == sets[2].id })
        #expect(workout.exercises[0].sets[third].weightKg == 102.5)
        workout.exercises[0].sets[third].editReps(7)
        workout.setEffort(10, for: sets[2].id, in: exercise.id)
        workout.setDone(true, set: sets[2].id, in: exercise.id)
        #expect(await workout.finish())
        #expect(workout.adjustmentPilotResults == [
            "Increases · Overridden 1/1 · In effort band 0/1 · RPE 10 1/1 · Missed reps 1/1"
        ])
    }

    @Test func manualTargetAndKeepTargetTakePrecedenceWhenPilotIsEnabled() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        workout.setDone(true, set: sets[0].id, in: exercise.id)
        workout.setEffort(10, for: sets[0].id, in: exercise.id)
        let proposal = try #require(workout.nextSetAdjustment(for: exercise.id))
        workout.keepNextSetTarget(proposal, in: exercise.id)
        workout.autoAdjustPendingSets = true
        workout.setEffort(9.5, for: sets[0].id, in: exercise.id)
        #expect(workout.nextSetAdjustment(for: exercise.id) == nil)
        let third = try #require(exercise.sets.firstIndex { $0.id == sets[2].id })
        workout.exercises[0].sets[third].editReps(6)
        workout.setEffort(10, for: sets[1].id, in: exercise.id)
        workout.setDone(true, set: sets[1].id, in: exercise.id)
        #expect(workout.exercises[0].sets[third].reps == 6)
        #expect(workout.appliedNextSetAdjustment(for: sets[2].id, in: exercise.id) == nil)
    }

    private var firstRevision: PolicyRevision {
        PolicyRevision(family: "strength.next-set-adjustment", revision: 2)
    }

    @Test func newSuggestionsCarryTheirRuleRevisionButRebuiltRowsDoNot() async throws {
        let fixture = await pilotWorkout()
        let workout = fixture.workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        workout.setDone(true, set: sets[0].id, in: exercise.id)
        workout.setEffort(10, for: sets[0].id, in: exercise.id)
        let offer = try #require(workout.nextSetAdjustment(for: exercise.id))
        #expect(offer.policy == firstRevision)
        workout.applyNextSetAdjustment(offer, to: exercise.id)

        let resumed = model(store: fixture.store, draft: fixture.draft, at: now)
        await resumed.resumeSavedWorkout()
        let rebuilt = try #require(resumed.nextSetAdjustment(for: exercise.id))
        #expect(rebuilt.isApplied)
        #expect(rebuilt.policy == nil)
    }

    @Test func automaticAdjustmentKeepsItsTargetAndDoesNotStampTheRebuiltRow() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        workout.autoAdjustPendingSets = true
        for set in sets.prefix(2) {
            workout.setDone(true, set: set.id, in: exercise.id)
            workout.setEffort(6, for: set.id, in: exercise.id)
        }
        #expect(workout.exercises[0].workingSets.map(\.weightKg) == [100, 100, 102.5, 100])
        let applied = try #require(workout.appliedNextSetAdjustment(for: sets[2].id, in: exercise.id))
        #expect(applied.policy == nil)
    }

    @Test func unitsAndLocaleDoNotChangeTheRuleRevision() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let set = exercise.workingSets[0]
        workout.setDone(true, set: set.id, in: exercise.id)
        workout.setEffort(10, for: set.id, in: exercise.id)
        let formats = [
            Format(locale: Locale(identifier: "en_US")),
            Format(locale: Locale(identifier: "es_ES"), weightUnit: .pounds)
        ]
        let offers = try formats.map { format in
            try #require(workout.exercises[0].nextSetAdjustment(
                incrementKg: 2.5, allowsIncrease: true, format: format
            ))
        }
        #expect(offers[0].title != offers[1].title)
        #expect(offers.map(\.policy) == [firstRevision, firstRevision])
        #expect(offers.map(\.replacement?.weightKg) == [90, 90])
    }

    @Test func aReducedDayStillIdentifiesReductionsAndOffersNoIncrease() async throws {
        let workout = await pilotWorkout().workout
        let exercise = try #require(workout.exercises.first)
        let sets = exercise.workingSets
        workout.exercises[0].isReducedDay = true
        for set in sets.prefix(2) {
            workout.setDone(true, set: set.id, in: exercise.id)
            workout.setEffort(6, for: set.id, in: exercise.id)
        }
        #expect(workout.nextSetAdjustment(for: exercise.id) == nil)
        workout.setEffort(10, for: sets[1].id, in: exercise.id)
        let offer = try #require(workout.nextSetAdjustment(for: exercise.id))
        #expect(offer.policy == firstRevision)
    }

    private struct PilotWorkout {
        let workout: WorkoutModel
        let store: TestStore
        let draft: DraftStore
    }

    private func pilotWorkout() async -> PilotWorkout {
        let previous = StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: (0..<4).map { _ in
                WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
            })]
        )
        let store = TestStore(exercises: [bench], sessions: [previous])
        let draft = DraftStore()
        let workout = model(store: store, draft: draft, at: now)
        let prescription = RoutinePrescription(
            exerciseID: bench.id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 7)
        )
        await workout.start(Routine(name: "Push", exerciseIDs: [bench.id], prescriptions: [prescription]))
        #expect(workout.exercises.first?.workingSets.map(\.weightKg) == [100, 100, 100, 100])
        return PilotWorkout(workout: workout, store: store, draft: draft)
    }

    @Test func aRelaunchPreservesTheRoutineEditsNotesAndAdjustedRest() async throws {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        let routine = Routine(name: "Push A", focus: .strength, exerciseIDs: [bench.id])
        await first.start(routine)

        let exerciseID = first.exercises[0].id
        first.exercises[0].sets[0].weightKg = 52.5
        first.exercises[0].sets[0].reps = 4
        first.exercises[0].sets[0].rpe = 8
        first.setDone(true, set: first.exercises[0].sets[0].id, in: exerciseID)
        first.rest.addTime()
        first.exercises[0].sets[1].weightKg = 55
        first.exercises[0].notes = "  Used the new bench.  "
        first.sessionNotes = "  Felt strong.  "
        await first.setEffortScale(.repsInReserve)
        let expectedExercises = first.exercises
        let reopenedAt = now.addingTimeInterval(35)
        let expectedRest = first.rest.state(at: reopenedAt)
        #expect(await store.sessions(from: .distantPast, to: .distantFuture).isEmpty)

        let reopened = model(store: store, draft: draft, at: reopenedAt)
        #expect(reopened.canResumeWorkout)
        #expect(!reopened.isSessionActive)
        #expect(reopened.recoverableWorkoutName == "Push A")
        reopened.start(name: "Can't replace a pending draft")
        #expect(!reopened.isSessionActive)

        await reopened.resumeSavedWorkout()
        #expect(!reopened.needsDraftRecovery)
        #expect(reopened.startedAt == now)
        #expect(reopened.sessionRoutine == routine)
        #expect(reopened.sessionFocus == .strength)
        #expect(reopened.sessionNotes == "  Felt strong.  ")
        #expect(reopened.exercises == expectedExercises)
        #expect(reopened.showsRepsInReserve)
        #expect(reopened.rest.state(at: reopenedAt) == expectedRest)

        #expect(await reopened.finish(countingUnfinished: false))
        let saved = await store.sessions(from: .distantPast, to: .distantFuture)
        let session = try #require(saved.first)
        #expect(saved.count == 1)
        #expect(session.startedAt == now)
        #expect(session.notes == "Felt strong.")
        #expect(session.routineID == routine.id)
        #expect(session.entries.first?.notes == "Used the new bench.")
        #expect(session.entries.first?.sets.map(\.weightKg) == [52.5])
        #expect(session.entries.first?.countsForProgression == false)
        #expect(draft.data == nil)
    }

    @Test func aDraftSavedBeforeLastTimeExistedStillResumes() async throws {
        let earlier = StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-3 * 86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: [WorkoutSet(weightKg: 60, reps: 8)])]
        )
        let store = TestStore(exercises: [bench], sessions: [earlier])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        await first.load()
        first.start()
        await first.add(exerciseID: bench.id)
        // Renaming the key leaves the draft as an older build wrote it: decoding ignores unknown keys.
        let saved = try #require(draft.data.flatMap { String(data: $0, encoding: .utf8) })
        #expect(saved.contains("\"lastTime\""))
        draft.data = Data(saved.replacingOccurrences(of: "\"lastTime\"", with: "\"unknownKey\"").utf8)

        let reopened = model(store: store, draft: draft, at: now.addingTimeInterval(60))
        await reopened.resumeSavedWorkout()

        let exercise = try #require(reopened.exercises.first)
        #expect(exercise.summary.lastTimeLine == "Last time: no sets logged yet")
    }

    @Test func failedCommitKeepsTheDraftAvailableForAnotherLaunch() async throws {
        let store = TestStore(exercises: [bench])
        let workouts = FailingWorkoutRepository()
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now, workouts: workouts)
        first.start()
        await first.add(bench)
        first.exercises[0].sets[0].weightKg = 50
        first.exercises[0].sets[0].differentExecutionStandard = true
        first.exercises[0].sets[0].isDone = true

        #expect(await !first.finish())
        #expect(first.canRetryFinish)
        #expect(first.isSessionActive)
        #expect(draft.data != nil)

        await workouts.allowSaving()
        let reopened = model(store: store, draft: draft, at: now, workouts: workouts)
        await reopened.resumeSavedWorkout()
        #expect(reopened.exercises[0].sets[0].weightKg == 50)
        #expect(reopened.exercises[0].sets[0].differentExecutionStandard == true)
        #expect(await reopened.finish())
        #expect(await workouts.sessions(from: .distantPast, to: .distantFuture).count == 1)
    }

    @Test func aCommittedDraftLeftOnDiskDoesNotReopenOrDuplicateHistory() async throws {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        first.start()
        await first.add(bench)
        first.exercises[0].sets[0].isDone = true

        draft.refusesRemoval = true
        #expect(await first.finish())
        #expect(!first.isSessionActive)
        #expect(draft.data != nil)
        let saved = await store.sessions(from: .distantPast, to: .distantFuture)
        #expect(saved.count == 1)

        // Even if the finish time or date is corrected in History, the saved ID still matches.
        var corrected = try #require(saved.first)
        corrected.startedAt = now.addingTimeInterval(-300)
        try await store.save(corrected)

        draft.refusesRemoval = false
        let reopened = model(store: store, draft: draft, at: now.addingTimeInterval(60))
        await reopened.resumeSavedWorkout()
        #expect(!reopened.isSessionActive)
        #expect(!reopened.needsDraftRecovery)
        #expect(reopened.draftNotice != nil)
        #expect(draft.data == nil)
        #expect(await store.sessions(from: .distantPast, to: .distantFuture) == [corrected])
    }

    @Test func discardRemovesTheOnDiskDraftOnlyAfterSuccessfulCleanup() async {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        first.start()
        first.sessionNotes = "Remember this until discard succeeds"

        draft.refusesRemoval = true
        first.discard()
        #expect(first.isSessionActive)
        #expect(first.draftErrorMessage != nil)
        #expect(draft.data != nil)

        draft.refusesRemoval = false
        first.discard()
        #expect(!first.isSessionActive)
        #expect(draft.data == nil)
        #expect(!model(store: store, draft: draft, at: now).needsDraftRecovery)
    }

    @Test func discardingAfterRelaunchCancelsThePendingRestAlert() async {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let alerts = RecordingAlerts()
        let first = model(store: store, draft: draft, at: now, alerts: alerts)
        first.start()
        await first.add(bench)
        first.setDone(true, set: first.exercises[0].sets[0].id, in: first.exercises[0].id)
        await first.rest.alertsSettled()

        let reopened = model(store: store, draft: draft, at: now, alerts: alerts)
        #expect(!reopened.rest.isActive)
        reopened.discard()
        await reopened.rest.alertsSettled()
        #expect(await alerts.events.last == .cancelled)
        #expect(draft.data == nil)
    }

    @Test func unreadableDraftRequiresExplicitDiscardBeforeStartingAgain() {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let unreadable = Data("unreadable".utf8)
        draft.data = unreadable
        let reopened = model(store: store, draft: draft, at: now)

        #expect(reopened.needsDraftRecovery)
        #expect(!reopened.canResumeWorkout)
        #expect(reopened.draftErrorMessage != nil)
        reopened.start()
        #expect(!reopened.isSessionActive)
        #expect(draft.data == unreadable)

        reopened.discard()
        #expect(draft.data == nil)
        reopened.start()
        #expect(reopened.isSessionActive)
        #expect(draft.data != nil)
    }

    @Test func retryWritesTheCurrentEditsAfterAStorageError() async {
        let store = TestStore(exercises: [bench])
        let draft = DraftStore()
        let first = model(store: store, draft: draft, at: now)
        first.start()
        draft.refusesWrites = true
        first.sessionNotes = "Edited while storage was unavailable"
        #expect(first.draftErrorMessage != nil)

        draft.refusesWrites = false
        first.retryDraftAccess()
        #expect(first.draftErrorMessage == nil)
        let reopened = model(store: store, draft: draft, at: now)
        await reopened.resumeSavedWorkout()
        #expect(reopened.sessionNotes == first.sessionNotes)
    }
}
