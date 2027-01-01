import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class DraftStore: WorkoutDraftStore {
    var data: Data?

    func readDraft() -> Data? { data }

    func writeDraft(_ data: Data?) throws { self.data = data }
}

private typealias Outcome = RecommendationRecord.SetOutcome

/// ADR-0073: what is captured and how it resolves. Four sets of 8 at 100 kg and a target of RPE 7, so a first set
/// rated 10 suggests 90 kg for the second.
@MainActor
@Suite("Next-set recommendation outcomes")
struct RecommendationOutcomeTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private let first = PolicyRevision(family: "strength.next-set-adjustment", revision: 2)
    private let second = PolicyRevision(family: "strength.next-set-adjustment", revision: 3)

    private struct Session {
        let workout: WorkoutModel
        let store: TestStore
        let draft: DraftStore
        let exercise: DraftExercise.ID
        let sets: [DraftSet.ID]
    }

    private func model(_ store: TestStore, _ draft: DraftStore) -> WorkoutModel {
        let date = now
        return WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, draftStore: draft,
            clock: { date }
        )
    }

    private func session(profile: AthleteProfile = AthleteProfile()) async throws -> Session {
        let previous = StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: (0..<4).map { _ in
                WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
            })]
        )
        let store = TestStore(exercises: [bench], sessions: [previous])
        try await store.save(profile)
        let draft = DraftStore()
        let workout = model(store, draft)
        let prescription = RoutinePrescription(
            exerciseID: bench.id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 7)
        )
        await workout.start(Routine(name: "Push", exerciseIDs: [bench.id], prescriptions: [prescription]))
        let exercise = try #require(workout.exercises.first)
        return Session(
            workout: workout, store: store, draft: draft, exercise: exercise.id,
            sets: exercise.workingSets.map(\.id)
        )
    }

    private func resume(_ session: Session, policy: PolicyRevision? = nil) async -> Session {
        let workout = model(session.store, session.draft)
        workout.installedPolicy = policy
        await workout.load()
        await workout.resumeSavedWorkout()
        return Session(
            workout: workout, store: session.store, draft: session.draft, exercise: session.exercise,
            sets: session.sets
        )
    }

    private func complete(_ index: Int, rpe: Double?, in session: Session) {
        session.workout.setEffort(rpe, for: session.sets[index], in: session.exercise)
        session.workout.setDone(true, set: session.sets[index], in: session.exercise)
    }

    /// Displays the current row, as the view does.
    @discardableResult
    private func show(_ session: Session) throws -> NextSetAdjustment {
        let row = try #require(session.workout.nextSetAdjustment(for: session.exercise))
        session.workout.nextSetAdjustmentShown(row, in: session.exercise)
        return row
    }

    private func edit(_ index: Int, in session: Session, _ change: (inout DraftSet) -> Void) throws {
        let position = try #require(session.workout.exercises[0].sets.firstIndex { $0.id == session.sets[index] })
        change(&session.workout.exercises[0].sets[position])
    }

    private func records(_ session: Session) -> [RecommendationRecord] {
        session.workout.recommendationLog?.records ?? []
    }

    /// Finishes and returns the log as it comes back from an export.
    private func savedLog(_ session: Session) async throws -> RecommendationLog? {
        #expect(await session.workout.finish())
        let now = now
        let saved = await session.store.sessions(from: now, to: now)
        let exported = try BackupCodec.encode(BackupDocument(createdAt: now, sessions: saved))
        let restored = try BackupCodec.decode(exported).sessions
        #expect(restored.first?.recommendationLog == saved.first?.recommendationLog)
        return restored.first?.recommendationLog
    }

    private func actions(_ log: RecommendationLog?) -> [[String]] {
        log?.records.map { $0.sets.map(\.action) } ?? []
    }

    @Test func deliberatelyDifferentEffortDoesNotCountAsRepeatedMisses() async throws {
        let session = try await session()
        session.workout.exercises[0].target.sets[0].targetRPE = 6
        session.workout.exercises[0].target.sets[1].targetRPE = 8
        complete(0, rpe: 9, in: session)
        #expect(session.workout.nextSetAdjustment(for: session.exercise) == nil)
        complete(1, rpe: nil, in: session)
        #expect(session.workout.nextSetAdjustment(for: session.exercise) == nil)
        let summary = session.workout.exercises[0].summary.targetLine
        #expect(summary.contains("6") && summary.contains("8"))
    }

    @Test func aManualExposureStartsAtFirstDisplayAndKeepsWhatWasShown() async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        #expect(records(session).isEmpty)
        try show(session)
        try show(session)

        let log = try #require(try await savedLog(session))
        #expect(log.version == 1 && !log.automaticAtStart)
        let record = try #require(log.records.first)
        #expect(log.records.count == 1)
        #expect(record.kind == "nextSetAdjustment")
        #expect(record.shownAt == now)
        #expect(record.policy == first)
        #expect(record.entryID == session.exercise)
        #expect(record.sourceSetID == session.sets[0])
        #expect(record.base == .init(weightKg: 100, reps: 8, targetRPE: 7))
        #expect(record.proposed == .init(weightKg: 90, reps: 8, targetRPE: 7))
        #expect(record.sets == [Outcome(setID: session.sets[1], mode: "manual", wasApplied: false, action: "ignored")])
    }

    @Test func applyingMatchingSetsUndoAndResumeKeepOneRecord() async throws {
        var session = try await session()
        complete(0, rpe: 10, in: session)
        let row = try show(session)
        let id = try #require(records(session).first?.id)
        session.workout.applyNextSetAdjustment(row, to: session.exercise, matching: true)
        session = await resume(session)
        try show(session)
        let later = try #require(
            session.workout.appliedNextSetAdjustment(for: session.sets[3], in: session.exercise)
        )
        session.workout.undoNextSetAdjustment(later, in: session.exercise)
        complete(1, rpe: 7, in: session)

        let log = try #require(try await savedLog(session))
        #expect(log.records.map(\.id) == [id])
        #expect(log.records.first?.sets.map(\.setID) == Array(session.sets[1...]))
        #expect(actions(log) == [["applied", "applied", "dismissed"]])
        #expect(log.records.first?.sets.allSatisfy { $0.wasApplied && $0.mode == "manual" } == true)
    }

    @Test func keptAndEditedSuggestionsAreDismissedOrChanged() async throws {
        let kept = try await session()
        complete(0, rpe: 10, in: kept)
        kept.workout.keepNextSetTarget(try show(kept), in: kept.exercise)
        #expect(actions(try await savedLog(kept)) == [["dismissed"]])

        let edited = try await session()
        complete(0, rpe: 10, in: edited)
        try show(edited)
        try edit(1, in: edited) { $0.editWeight(95) }
        let log = try await savedLog(edited)
        #expect(actions(log) == [["changed"]])
        #expect(log?.records.first?.sets.first?.wasApplied == false)
    }

    @Test(arguments: [false, true])
    func onlyEditsBeforeCompletionOrADifferentWeightChangeAnAppliedSet(automatic: Bool) async throws {
        func applied() async throws -> Session {
            let session = try await session()
            session.workout.autoAdjustPendingSets = automatic
            complete(0, rpe: 10, in: session)
            if !automatic { session.workout.applyNextSetAdjustment(try show(session), to: session.exercise) }
            return session
        }
        let mode = automatic ? "automatic" : "manual"

        let repsAfter = try await applied()
        complete(1, rpe: 7, in: repsAfter)
        try edit(1, in: repsAfter) { $0.editReps(6) }
        let kept = try #require(try await savedLog(repsAfter))
        #expect(kept.records.first?.sets == [
            Outcome(setID: repsAfter.sets[1], mode: mode, wasApplied: true, action: "applied")
        ])

        let weightAfter = try await applied()
        complete(1, rpe: 7, in: weightAfter)
        try edit(1, in: weightAfter) { $0.editWeight(92.5) }
        #expect(actions(try await savedLog(weightAfter)) == [["changed"]])

        let repsBefore = try await applied()
        try edit(1, in: repsBefore) { $0.editReps(6) }
        complete(1, rpe: 7, in: repsBefore)
        #expect(actions(try await savedLog(repsBefore)) == [["changed"]])

        let editedThenRemoved = try await applied()
        try edit(1, in: editedThenRemoved) { $0.editWeight(95) }
        editedThenRemoved.workout.removeSet(editedThenRemoved.sets[1], from: editedThenRemoved.exercise)
        #expect(actions(try await savedLog(editedThenRemoved)) == [["changed"]])

        let undone = try await applied()
        let row = try #require(undone.workout.nextSetAdjustment(for: undone.exercise))
        undone.workout.undoNextSetAdjustment(row, in: undone.exercise)
        let log = try await savedLog(undone)
        #expect(log?.records.first?.sets == [
            Outcome(setID: undone.sets[1], mode: mode, wasApplied: true, action: "dismissed")
        ])
    }

    @Test func anAutomaticExposureStartsAtExecutionBeforeAnyRowIsDrawn() async throws {
        var profile = AthleteProfile()
        profile.automaticNextSetAdjustment = true
        let session = try await session(profile: profile)
        complete(0, rpe: 10, in: session)
        let record = try #require(records(session).first)
        try show(session)

        let log = try #require(try await savedLog(session))
        #expect(log.automaticAtStart)
        #expect(log.records.map(\.id) == [record.id])
        #expect(record.shownAt == now && record.policy == first)
        #expect(record.proposed?.weightKg == 90)
        #expect(log.records.first?.sets == [
            Outcome(setID: session.sets[1], mode: "automatic", wasApplied: true, action: "applied")
        ])
    }

    @Test func aCorrectedOrUntickedSourceWithdrawsAndTheSameProposalReopens() async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        let id = try #require(records(session).first?.id)
        session.workout.setDone(false, set: session.sets[0], in: session.exercise)
        #expect(actions(session.workout.recommendationLog) == [["withdrawn"]])
        session.workout.setDone(true, set: session.sets[0], in: session.exercise)
        try show(session)
        #expect(records(session).map(\.id) == [id])
        session.workout.setEffort(nil, for: session.sets[0], in: session.exercise)

        let log = try await savedLog(session)
        #expect(log?.records.map(\.id) == [id])
        #expect(actions(log) == [["withdrawn"]])
    }

    @Test func aCorrectedInputUpdatesTheSameRevisionInPlaceAndStartsANewRecordUnderAnother() async throws {
        var session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        let id = try #require(records(session).first?.id)
        session.workout.setEffort(8.5, for: session.sets[0], in: session.exercise)
        try show(session)
        #expect(records(session).map(\.id) == [id])
        #expect(records(session).first?.proposed == nil)

        session = await resume(session, policy: second)
        session.workout.setEffort(10, for: session.sets[0], in: session.exercise)
        try show(session)
        let log = try #require(try await savedLog(session))
        #expect(actions(log) == [["withdrawn"], ["ignored"]])
        #expect(log.records.map(\.policy) == [first, second])
    }

    @Test func aRemovedSuggestedSetIsWithdrawnButKeepsItsRecord() async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        session.workout.removeSet(session.sets[1], from: session.exercise)
        #expect(actions(try await savedLog(session)) == [["withdrawn"]])
    }

    @Test(arguments: ["load", "increment"])
    func rewritingTargetsWithdrawsWhatWasNotAnswered(change: String) async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        session.workout.applyNextSetAdjustment(try show(session), to: session.exercise, matching: true)
        let later = try #require(
            session.workout.appliedNextSetAdjustment(for: session.sets[3], in: session.exercise)
        )
        session.workout.undoNextSetAdjustment(later, in: session.exercise)
        try edit(2, in: session) { $0.editWeight(92.5) }
        if change == "load" {
            session.workout.useAvailableLoad("95", for: session.exercise, differentEquipment: false)
        } else {
            #expect(await session.workout.saveLoadIncrement("20", for: session.exercise))
        }

        let log = try await savedLog(session)
        #expect(log?.records.first?.sets.map(\.action) == ["withdrawn", "changed", "dismissed"])
    }

    @Test func anIdenticalProposalAfterARewriteReopensAsUnanswered() async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        session.workout.applyNextSetAdjustment(try show(session), to: session.exercise)
        let id = try #require(records(session).first?.id)
        #expect(await session.workout.saveLoadIncrement("5", for: session.exercise))
        try show(session)

        let log = try await savedLog(session)
        #expect(log?.records.map(\.id) == [id])
        #expect(log?.records.first?.sets == [
            Outcome(setID: session.sets[1], mode: "manual", wasApplied: false, action: "ignored")
        ])
    }

    @Test func anOlderRecordKeepsRevisionOneThroughAManualActionUnderRevisionTwo() async throws {
        var session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        let id = try #require(records(session).first?.id)

        session = await resume(session, policy: second)
        let row = try show(session)
        #expect(row.policy == second)
        session.workout.keepNextSetTarget(row, in: session.exercise)
        complete(1, rpe: 10, in: session)
        try show(session)

        let log = try #require(try await savedLog(session))
        #expect(log.records.count == 2)
        #expect(log.records.first?.id == id)
        #expect(log.records.map(\.policy) == [first, second])
        #expect(actions(log) == [["dismissed"], ["ignored"]])
    }

    @Test func anOlderRecordKeepsRevisionOneThroughAnAutomaticPathUnderRevisionTwo() async throws {
        var session = try await session()
        session.workout.autoAdjustPendingSets = true
        complete(0, rpe: 10, in: session)
        let id = try #require(records(session).first?.id)

        session = await resume(session, policy: second)
        let row = try #require(session.workout.nextSetAdjustment(for: session.exercise))
        session.workout.undoNextSetAdjustment(row, in: session.exercise)
        complete(1, rpe: 10, in: session)

        let log = try #require(try await savedLog(session))
        #expect(log.records.first?.id == id)
        #expect(log.records.map(\.policy) == [first, second])
        #expect(log.records.flatMap(\.sets).map(\.mode) == ["automatic", "automatic"])
        #expect(actions(log) == [["dismissed"], ["applied"]])
    }
}

/// Rating before ticking, which workouts keep a log at all, and the per-workout automatic switch.
extension RecommendationOutcomeTests {
    @Test(arguments: [10, 8.5])
    func ratingTheSuggestedSetBeforeTickingItIsIgnoredNotWithdrawn(sourceRPE: Double) async throws {
        let session = try await session()
        complete(0, rpe: sourceRPE, in: session)
        try show(session)
        #expect((records(session).first?.proposed == nil) == (sourceRPE == 8.5))
        session.workout.setEffort(7, for: session.sets[1], in: session.exercise)
        #expect(actions(session.workout.recommendationLog) == [["unresolved"]])
        session.workout.setDone(true, set: session.sets[1], in: session.exercise)
        #expect(actions(try await savedLog(session)) == [["ignored"]])
    }

    @Test(arguments: [10, 8.5], [false, true])
    func theReturningProposalReopensARatedSuggestedSet(sourceRPE: Double, changed: Bool) async throws {
        let session = try await session()
        complete(0, rpe: sourceRPE, in: session)
        try show(session)
        session.workout.setEffort(7, for: session.sets[1], in: session.exercise)
        session.workout.setDone(false, set: session.sets[0], in: session.exercise)
        #expect(actions(session.workout.recommendationLog) == [["withdrawn"]])
        // 10 proposes a lower target and 8.5 is advice only, so swapping them changes the proposal.
        complete(0, rpe: changed ? (sourceRPE == 10 ? 8.5 : 10) : sourceRPE, in: session)
        #expect(actions(session.workout.recommendationLog) == [[changed ? "withdrawn" : "unresolved"]])
        session.workout.setDone(true, set: session.sets[1], in: session.exercise)
        #expect(actions(try await savedLog(session)) == [[changed ? "withdrawn" : "ignored"]])
    }

    @Test(arguments: ["unrated", "unticked", "changed"])
    func ratingThenCorrectingTheSourceStillWithdraws(correction: String) async throws {
        let session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        session.workout.setEffort(7, for: session.sets[1], in: session.exercise)
        switch correction {
        case "unrated": session.workout.setEffort(nil, for: session.sets[0], in: session.exercise)
        case "unticked": session.workout.setDone(false, set: session.sets[0], in: session.exercise)
        default: session.workout.setEffort(8.5, for: session.sets[0], in: session.exercise)
        }
        #expect(actions(session.workout.recommendationLog) == [["withdrawn"]])
    }

    @Test func aRecordedWorkoutWithoutExposuresKeepsAnEmptyLog() async throws {
        let session = try await session()
        complete(0, rpe: 7, in: session)
        #expect(try await savedLog(session) == RecommendationLog(automaticAtStart: false))
    }

    @Test func nothingIsRecordedWhileRecordingIsOff() async throws {
        var profile = AthleteProfile()
        profile.setRecordsRecommendations(false, at: now)
        let session = try await session(profile: profile)
        complete(0, rpe: 10, in: session)
        try show(session)
        #expect(try await savedLog(session) == nil)
    }

    @Test(arguments: [false, true])
    func turningRecordingOffDuringAWorkoutDropsItsLog(andOnAgain: Bool) async throws {
        for refreshesScreen in [false, true] {
            let session = try await session()
            complete(0, rpe: 10, in: session)
            try show(session)
            var profile = try await session.store.profile()
            profile.setRecordsRecommendations(false, at: now)
            if andOnAgain { profile.setRecordsRecommendations(true, at: now.addingTimeInterval(60)) }
            try await session.store.save(profile)
            if refreshesScreen {
                await session.workout.applySettingsChanges()
                #expect(session.workout.recommendationLog == nil)
                try show(session)
            }
            #expect(try await savedLog(session) == nil)
        }
    }

    @Test(arguments: [false, true])
    func turningRecordingOffBeforeResumingDropsTheDraftLog(andOnAgain: Bool) async throws {
        var session = try await session()
        complete(0, rpe: 10, in: session)
        try show(session)
        var profile = try await session.store.profile()
        profile.setRecordsRecommendations(false, at: now)
        if andOnAgain { profile.setRecordsRecommendations(true, at: now.addingTimeInterval(60)) }
        try await session.store.save(profile)

        session = await resume(session)
        #expect(session.workout.recommendationLog == nil)
        #expect(try await savedLog(session) == nil)
    }

    @Test func aDraftSavedBeforeRecordingResumesWithoutALog() async throws {
        var session = try await session()
        complete(0, rpe: 10, in: session)
        let saved = try #require(session.draft.data.flatMap { String(data: $0, encoding: .utf8) })
        #expect(saved.contains("\"recommendationLog\""))
        session.draft.data = Data(
            saved.replacingOccurrences(of: "\"recommendationLog\"", with: "\"unknownKey\"").utf8
        )

        session = await resume(session)
        try show(session)
        #expect(try await savedLog(session) == nil)
    }

    @Test(arguments: [false, true])
    func theWorkoutSwitchOverridesThePreferenceForThatWorkoutOnly(preference: Bool) async throws {
        var profile = AthleteProfile()
        profile.automaticNextSetAdjustment = preference
        var session = try await session(profile: profile)
        #expect(session.workout.autoAdjustPendingSets == preference)
        session.workout.autoAdjustPendingSets = !preference

        session = await resume(session)
        #expect(session.workout.autoAdjustPendingSets == !preference)
        complete(0, rpe: 10, in: session)
        #expect(records(session).isEmpty == preference)
        let log = try await savedLog(session)
        #expect(log?.automaticAtStart == preference)

        session.workout.start()
        #expect(session.workout.autoAdjustPendingSets == preference)
        let stored = try await session.store.profile()
        #expect(stored.autoAdjustsNextSet == preference)
    }
}
