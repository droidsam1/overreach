import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private actor TrialJournal: DiagnosticSink {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func hasPartialPlanLoad() -> Bool { entries.contains { $0.operation == .planLoad && $0.outcome == .partial } }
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

private struct TrialMetrics: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let recorded: [RunActivity]
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        recorded.filter { $0.startedAt >= start && $0.startedAt < end }
    }
}

private struct FailingTrialMetrics: MetricsSource {
    let kind = DataSourceKind.garmin
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { throw Failure.read }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { throw Failure.read }
    enum Failure: Error { case read }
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
        var restored = await fixture.store.profile()
        #expect(restored.volumeTrial == trial)
        restored.volumeTrial = nil
        #expect(restored == fixture.original)
        #expect(!relaunched.canUndo)
    }
    @Test func followUpAfterReloadAndUndo() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let after = day.adding(days: 15, calendar: .current).startDate()
        let review = VolumeTrialReviewModel(profiles: fixture.profiles, workouts: fixture.store,
                                            exercises: fixture.store, sources: [], clock: { after }, calendar: .current)
        await review.load()
        #expect(review.reading?.result == .indeterminate)
        #expect(review.reading?.missedWeeks == 1)
        await fixture.model.undo()
        await review.load()
        #expect(review.reading?.result == .indeterminate)
        #expect(await fixture.store.profile().volumeTrial != nil)
        var replaced = await fixture.store.profile()
        replaced.volumeTrial = nil
        try await fixture.store.save(replaced)
        await review.load()
        #expect(review.reading == nil && !review.loading && review.exerciseName == nil)
    }

    @Test func concurrentRunningIncreaseRemainsContext() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let before = day.adding(days: 1, calendar: .current).startDate()
        let during = day.adding(days: 8, calendar: .current).startDate()
        let after = day.adding(days: 15, calendar: .current).startDate()
        let metrics = TrialMetrics(recorded: [
            .init(id: "before", source: .appleHealth, startedAt: before, durationSeconds: 1800, distanceMeters: 5000),
            .init(id: "during", source: .appleHealth, startedAt: during, durationSeconds: 3600,
                  distanceMeters: 10000),
        ])
        let review = VolumeTrialReviewModel(profiles: fixture.profiles, workouts: fixture.store,
                                            exercises: fixture.store, sources: [metrics],
                                            clock: { after }, calendar: .current)
        await review.load()
        #expect(review.baselineKm == 5 && review.trialKm == 10)
        #expect(review.runningIncreased)
        #expect(review.reading?.result == .indeterminate)
    }
    @Test func explicitRunSeparationIsRespected() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let before = day.adding(days: 1, calendar: .current).startDate()
        let during = day.adding(days: 8, calendar: .current).startDate()
        let after = day.adding(days: 15, calendar: .current).startDate()
        let metrics = TrialMetrics(recorded: [
            .init(id: "before", source: .appleHealth, startedAt: before, durationSeconds: 1800, distanceMeters: 5000),
            .init(id: "g", source: .garmin, startedAt: during, durationSeconds: 1800, distanceMeters: 5000),
            .init(id: "a", source: .appleHealth, startedAt: during, durationSeconds: 1800, distanceMeters: 4000),
        ])
        let choices: [RunMatchPair: RunMatchChoice] = [.init(garminID: "g", appleHealthID: "a"): .separate]
        let review = VolumeTrialReviewModel(profiles: fixture.profiles, workouts: fixture.store,
                                            exercises: fixture.store, sources: [metrics], clock: { after },
                                            calendar: .current, runChoices: choices)
        await review.load()
        #expect(review.trialKm == 9)
        #expect(!review.contextPartial)
    }
    @Test func ambiguousRunningDoesNotClaimAnIncrease() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let before = day.adding(days: 1, calendar: .current).startDate()
        let during = day.adding(days: 8, calendar: .current).startDate()
        let after = day.adding(days: 15, calendar: .current).startDate()
        let metrics = TrialMetrics(recorded: [
            .init(id: "g1", source: .garmin, startedAt: before, durationSeconds: 1800, distanceMeters: 10000),
            .init(id: "g2", source: .garmin, startedAt: before, durationSeconds: 1800, distanceMeters: 10000),
            .init(id: "a", source: .appleHealth, startedAt: before, durationSeconds: 1800, distanceMeters: 10000),
            .init(id: "other", source: .appleHealth, startedAt: before.addingTimeInterval(7200),
                  durationSeconds: 1800, distanceMeters: 1000),
            .init(id: "trial", source: .appleHealth, startedAt: during, durationSeconds: 1800, distanceMeters: 5000),
        ])
        let review = VolumeTrialReviewModel(profiles: fixture.profiles, workouts: fixture.store,
                                            exercises: fixture.store, sources: [metrics], clock: { after },
                                            calendar: .current)
        await review.load()
        #expect(review.runningPartial)
        #expect(!review.runningIncreased)
    }
    @Test func failedContextIsRecordedAsPartial() async throws {
        let fixture = try await fixture()
        fixture.model.makePreview()
        await fixture.model.confirm()
        let after = day.adding(days: 15, calendar: .current).startDate()
        let review = VolumeTrialReviewModel(profiles: fixture.profiles, workouts: fixture.store,
                                            exercises: fixture.store, sources: [FailingTrialMetrics()],
                                            clock: { after }, calendar: .current, diagnostics: fixture.journal)
        await review.load()
        #expect(review.contextPartial)
        #expect(await fixture.journal.hasPartialPlanLoad())
    }
}
