import Domain
import Foundation
import PresentationKit
import Testing

private actor FeedbackStore: WorkoutRepository {
    private(set) var byID: [UUID: StrengthSession]
    private var failsSaving = false

    init(_ sessions: [StrengthSession]) {
        byID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
    }

    func failSaving() { failsSaving = true }
    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] {
        byID.values.filter { $0.startedAt >= start && $0.startedAt <= end }
    }
    func save(_ session: StrengthSession) async throws {
        if failsSaving { throw CocoaError(.fileWriteUnknown) }
        byID[session.id] = session
    }
    func deleteSession(id: UUID) async throws { byID[id] = nil }
}

@MainActor
@Suite("Session feedback")
struct SessionFeedbackTests {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func session(rpe: Double? = nil, notes: String? = nil) -> StrengthSession {
        StrengthSession(
            name: "Push", startedAt: start, endedAt: start.addingTimeInterval(3_600), sessionRPE: rpe,
            notes: notes
        )
    }

    private func loaded(_ session: StrengthSession, _ store: FeedbackStore) async -> SessionFeedbackModel {
        let model = SessionFeedbackModel(sessionID: session.id, startedAt: session.startedAt, workouts: store)
        await model.load()
        return model
    }

    @Test func choosingAnEffortSavesItOnTheSession() async {
        let session = session(notes: "Felt strong")
        let store = FeedbackStore([session])
        let model = await loaded(session, store)

        await model.select(8)

        #expect(await store.byID[session.id]?.sessionRPE == 8)
        #expect(await store.byID[session.id]?.notes == "Felt strong")
        #expect(model.selected == 8)
    }

    @Test func aReopenedSessionShowsTheSavedAnswerAndWritesNothing() async {
        let session = session(rpe: 6, notes: "Elbow a bit stiff")
        let model = await loaded(session, FeedbackStore([session]))

        #expect(model.selected == 6)
        #expect(model.notes == "Elbow a bit stiff")
        #expect(!model.canSaveNotes)
    }

    @Test func choosingTheSavedEffortAgainClearsIt() async {
        let session = session(rpe: 6)
        let store = FeedbackStore([session])
        let model = await loaded(session, store)

        await model.select(6)

        #expect(await store.byID[session.id]?.sessionRPE == nil)
    }

    @Test func anImportedHalfPointIsShownAndKeptUntilAnotherIsChosen() async {
        let session = session(rpe: 7.5)
        let store = FeedbackStore([session])
        let model = await loaded(session, store)

        #expect(model.selected == nil)
        #expect(model.savedText != nil)
        model.notes = "Good day"
        await model.saveNotes()
        #expect(await store.byID[session.id]?.sessionRPE == 7.5)
        #expect(await store.byID[session.id]?.notes == "Good day")
    }

    @Test func nothingIsWrittenBeforeTheStoredSessionIsRead() async {
        let session = session(rpe: 4, notes: "Kept")
        let store = FeedbackStore([session])
        let model = SessionFeedbackModel(sessionID: session.id, startedAt: session.startedAt, workouts: store)

        await model.select(9)
        await model.saveNotes()

        #expect(await store.byID[session.id] == session)
    }

    @Test func aFailedSaveIsReportedAndKeepsTheStoredValue() async {
        let session = session()
        let store = FeedbackStore([session])
        let model = await loaded(session, store)
        await store.failSaving()

        await model.select(5)

        #expect(model.selected == nil)
        #expect(model.errorMessage != nil)
    }
}
