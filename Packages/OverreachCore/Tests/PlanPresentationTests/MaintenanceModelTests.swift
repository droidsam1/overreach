import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing
import TrainingServices

@MainActor
struct MaintenanceModelTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var calendar: Calendar { Calendar(identifier: .gregorian) }

    private func fixture() async throws -> (MaintenanceModel, TestStore) {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let routine = Routine(name: "Strength", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(exerciseID: exercise.id,
                scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8)),
        ])
        let store = TestStore(exercises: [exercise], routines: [routine])
        var profile = AthleteProfile(goal: TrainingGoal(kind: .hybrid, priority: .running))
        profile.declaredBlocks = [TrainingBlock(
            focus: .strength, start: CalendarDay(now, calendar: calendar), plannedWeeks: 6,
            isDeclared: true, routineIDs: [routine.id], sessionsPerWeek: 3
        )]
        try await store.save(profile)
        let model = MaintenanceModel(
            planning: MaintenancePlanning(profiles: store, routines: store, exercises: store, progression: store),
            profiles: store, now: now, calendar: calendar
        )
        await model.load()
        return (model, store)
    }

    @Test func previewCustomDoseConfirmUndoAndReentry() async throws {
        let (model, store) = try await fixture()
        let routine = try #require(try await store.allRoutines().first)
        #expect(model.rows.first?.before == 3)
        #expect(model.rows.first?.after == 2)
        #expect(model.projection.contains("9 → 6"))
        #expect(try await store.profile().strengthMaintenance == nil)
        model.priority = .running
        model.end = now.addingTimeInterval(21 * 86_400)
        model.review = now.addingTimeInterval(7 * 86_400)
        model.setSets(1, at: 0)
        #expect(model.projection.contains("9 → 3"))
        await model.confirm()
        let saved = try await store.profile()
        #expect(saved.strengthMaintenance?.priority == .running)
        #expect(saved.strengthMaintenance?.doses.first?.sets == 1)
        #expect(saved.goal?.effectivePriority == .running)
        #expect(try await store.allRoutines() == [routine])
        #expect(model.canUndo)
        await model.undo()
        #expect(try await store.profile().strengthMaintenance == nil)
        await model.confirm()
        await model.finish()
        #expect(try await store.profile().strengthMaintenance == nil)
        await model.undo()
        #expect(try await store.profile().strengthMaintenance?.doses.first?.sets == 1)
    }

    @Test func stalePreviewAndConcurrentUndoAreRejected() async throws {
        let (model, store) = try await fixture()
        var concurrent = try await store.profile()
        concurrent.goal?.priority = .strength
        try await store.save(concurrent)
        await model.confirm()
        #expect(model.errorMessage != nil)
        #expect(try await store.profile().strengthMaintenance == nil)
        await model.load()
        await model.confirm()
        #expect(model.canUndo)
        var other = try await store.profile()
        other.strengthMaintenance?.priority = .busySchedule
        try await store.save(other)
        await model.undo()
        #expect(model.errorMessage != nil)
        #expect(try await store.profile().strengthMaintenance?.priority == .busySchedule)
    }

    @Test func invalidDatesScopeAndWriteFailuresKeepPreview() async throws {
        let (model, store) = try await fixture()
        model.end = now.addingTimeInterval(-86_400)
        #expect(!model.canConfirm)
        model.end = now
        model.exclude(at: 0)
        #expect(!model.canConfirm)
        model.resetScope()
        #expect(model.canConfirm)
        await store.setFailing(true)
        await model.confirm()
        #expect(model.errorMessage != nil)
        #expect(model.rows.first?.after == 2)
        #expect(!model.didSave)
    }

    @Test func failedInitialLoadRetryKeepsMaintenanceDraft() async throws {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let routine = Routine(name: "Strength", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(exerciseID: exercise.id,
                scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8)),
        ])
        let store = TestStore(exercises: [exercise], routines: [routine])
        let model = MaintenanceModel(
            planning: MaintenancePlanning(profiles: store, routines: store, exercises: store, progression: store),
            profiles: store, now: now, calendar: calendar
        )
        await model.load()
        model.priority = .running
        model.end = now.addingTimeInterval(21 * 86_400)
        model.setSets(1, at: 0)
        await store.setFailing(true)
        await model.load()
        await store.setFailing(false)
        await model.load()
        #expect(model.priority == .running)
        #expect(model.end == now.addingTimeInterval(21 * 86_400))
        #expect(model.errorMessage == nil)
    }

    @Test func unknownPrescriptionOffersNoCalculatedDose() async {
        let exercise = Exercise(name: "Unknown", primaryMuscles: [], equipment: .other)
        let routine = Routine(name: "Unconfigured", exerciseIDs: [exercise.id])
        let store = TestStore(exercises: [exercise], routines: [routine])
        let model = MaintenanceModel(
            planning: MaintenancePlanning(profiles: store, routines: store, exercises: store, progression: store),
            profiles: store, now: now, calendar: calendar
        )
        await model.load()
        #expect(model.rows.isEmpty)
        #expect(!model.canConfirm)
        #expect(model.projection.contains("unavailable"))
    }

    @Test func exclusionStaysSpecificToRoutineAcrossHalfExampleAndReload() async throws {
        let (model, store) = try await fixture()
        let routine = try #require(try await store.allRoutines().first)
        let other = Routine(name: "Other", exerciseIDs: routine.exerciseIDs, prescriptions: routine.prescriptions)
        try await store.save(other)
        await model.load()
        #expect(model.rows.count == 2)
        let retained = try #require(model.rows.first?.title)
        model.exclude(at: 1)
        model.useHalfExample()
        #expect(model.rows.count == 1)
        await model.confirm()
        await model.load()
        #expect(model.rows.count == 1)
        #expect(model.rows.first?.title == retained)
    }

    @Test func datedProjectionIncludesUnchangedSessionsAfterIntentEnds() async throws {
        let (model, store) = try await fixture()
        let routine = try #require(try await store.allRoutines().first)
        var profile = try await store.profile()
        let today = CalendarDay(now, calendar: calendar)
        profile.goal?.setStrengthSchedule([
            PlannedStrength(day: today, routineID: routine.id),
            PlannedStrength(day: today.adding(days: 3, calendar: calendar), routineID: routine.id),
        ])
        try await store.save(profile)
        await model.load()
        #expect(model.projection.contains("6 → 5"))
        model.end = now.addingTimeInterval(6 * 86_400)
        #expect(model.projection.contains("6 → 4"))
    }
}
