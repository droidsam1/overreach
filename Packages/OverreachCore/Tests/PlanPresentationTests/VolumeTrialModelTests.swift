import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private actor TrialJournal: DiagnosticSink {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func hasFailure(_ reason: DiagnosticFailure) -> Bool {
        entries.contains { $0.operation == .planSave && $0.outcome == .failed(reason: reason) }
    }
}

private actor FailingTrialProfiles: ProfileRepository {
    let store: TestStore
    var fail = false
    init(_ store: TestStore) { self.store = store }
    func setFailure(_ value: Bool) { fail = value }
    func profile() async throws -> AthleteProfile { await store.profile() }
    func save(_ profile: AthleteProfile) async throws {
        if fail { throw Failure.write }
        try await store.save(profile)
    }
    func updateProfile(_ change: @Sendable (inout AthleteProfile) throws -> Void) async throws {
        if fail { throw Failure.write }
        try await store.updateProfile(change)
    }
    enum Failure: Error { case write }
}

@MainActor
@Suite("Volume trial lifecycle")
struct VolumeTrialModelTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 1)
    private let lift = Exercise(name: "Bench", primaryMuscles: [.chest], progressionProfile: .primary)

    private struct Fixture {
        let store: TestStore
        let profiles: FailingTrialProfiles
        let journal: TrialJournal
        let model: VolumeTrialModel
        let original: AthleteProfile
    }

    private func fixture() async throws -> Fixture {
        let routine = Routine(name: "Upper", exerciseIDs: [lift.id], prescriptions: [
            .init(exerciseID: lift.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
        ])
        let store = TestStore(exercises: [lift], routines: [routine])
        var profile = AthleteProfile()
        profile.declaredBlocks = [.init(focus: .hypertrophy, start: day, plannedWeeks: 5,
                                        isDeclared: true, routineIDs: [routine.id])]
        try await store.save(profile)
        let profiles = FailingTrialProfiles(store)
        let journal = TrialJournal()
        let now = day.startDate()
        let model = VolumeTrialModel(profiles: profiles, routines: store, exercises: store, progression: store,
                                     clock: { now }, calendar: .current, diagnostics: journal)
        await model.load()
        model.routineID = routine.id
        model.exerciseID = lift.id
        return .init(store: store, profiles: profiles, journal: journal, model: model, original: profile)
    }

    @Test func cancelFailureAndConfirm() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        #expect(fixture.model.preview != nil)
        fixture.model.cancelPreview()
        #expect(fixture.model.preview == nil)
        #expect(await fixture.store.profile() == fixture.original)
        fixture.model.makePreview()
        await fixture.profiles.setFailure(true)
        await fixture.model.confirm()
        #expect(await fixture.store.profile() == fixture.original)
        #expect(await fixture.journal.hasFailure(.persistence))
        await fixture.profiles.setFailure(false)
        await fixture.model.confirm()
        #expect(await fixture.store.profile().volumeTrial != nil)
        #expect(fixture.model.canUndo)
    }

    @Test func relaunchAndStaleUndo() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let saved = await fixture.store.profile()
        let trial = try #require(saved.volumeTrial)
        let now = day.startDate()
        let relaunched = VolumeTrialModel(profiles: fixture.profiles, routines: fixture.store, exercises: fixture.store,
                                          progression: fixture.store, clock: { now }, calendar: .current,
                                          diagnostics: fixture.journal)
        await relaunched.load()
        #expect(relaunched.canUndo)
        let replacement = VolumeTrial(blockStart: day, entries: [])
        var edited = saved
        edited.volumeTrial = replacement
        try await fixture.store.save(edited)
        await relaunched.undo()
        #expect(await fixture.store.profile().volumeTrial == replacement)
        #expect(await fixture.journal.hasFailure(.conflict))
        try await fixture.store.save(saved)
        await relaunched.load()
        await fixture.profiles.setFailure(true)
        await relaunched.undo()
        #expect(await fixture.store.profile().volumeTrial == trial)
        await fixture.profiles.setFailure(false)
        await relaunched.undo()
        #expect(await fixture.store.profile() == fixture.original)
    }
}
