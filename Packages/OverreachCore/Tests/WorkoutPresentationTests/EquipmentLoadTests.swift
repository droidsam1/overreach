import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
private final class EquipmentDraftStore: WorkoutDraftStore {
    private var data: Data?

    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

private struct UnwritableEquipmentSettings: ProgressionSettingsRepository {
    private enum Failure: Error { case denied }

    func progressionSettings(for exerciseID: UUID) async -> ProgressionSettings? { nil }
    func save(_ settings: ProgressionSettings, for exerciseID: UUID) async throws { throw Failure.denied }
    func deleteProgressionSettings(for exerciseID: UUID) async throws { throw Failure.denied }
    func allProgressionSettings() async -> [UUID: ProgressionSettings] { [:] }
}

@MainActor
@Suite("Workout equipment settings")
struct EquipmentLoadTests {
    private let row = Exercise(name: "Cable Row", primaryMuscles: [.back], equipment: .cable)
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func store(weight: Double = 50) -> TestStore {
        TestStore(exercises: [row], sessions: (1...2).map { day in
            StrengthSession(
                name: "Pull", startedAt: now.addingTimeInterval(-Double(day) * 86_400),
                entries: [ExerciseEntry(exerciseID: row.id, sets: (0..<3).map { _ in
                    WorkoutSet(weightKg: weight, reps: 6, rpe: 8)
                })]
            )
        })
    }

    private func model(
        _ store: TestStore, draft: EquipmentDraftStore? = nil,
        progression: (any ProgressionSettingsRepository)? = nil
    ) -> WorkoutModel {
        let clock = now
        return WorkoutModel(
            workouts: store, exercises: store, progression: progression ?? store,
            profiles: store, draftStore: draft, clock: { clock }
        )
    }

    @Test func choosingAvailableLoadUpdatesDraftAndScoresTheAcceptedGoal() async throws {
        let store = store()
        let draft = EquipmentDraftStore()
        let first = model(store, draft: draft)
        await first.start(Routine(name: "Pull", exerciseIDs: [row.id]))

        let exercise = try #require(first.exercises.first)
        #expect(exercise.target.sets.map(\.weightKg) == [47.5, 47.5, 47.5])
        #expect(first.equipmentPreview(for: exercise.id, load: "45")?.changesDemand == false)
        #expect(first.exercises.first == exercise) // preview or cancel leaves the draft alone
        first.useAvailableLoad("45", for: exercise.id, differentEquipment: false)
        #expect(first.exercises.first?.workingSets.map(\.reps) == [10, 10, 10])
        #expect(await store.progressionSettings(for: row.id) == nil)

        let resumed = model(store, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        let pending = try #require(resumed.exercises.first)
        #expect(pending.target == first.exercises.first?.target)
        for set in pending.workingSets { resumed.setDone(true, set: set.id, in: pending.id) }
        #expect(await resumed.finish())
        #expect(resumed.summary?.rows.first?.outcome == .onTarget)
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.entries.first?.equipmentAdjustedTarget?.sets.map(\.reps) == [10, 10, 10])
    }

    @Test func editingTheIncrementKeepsCompletedAndManuallyEditedFields() async throws {
        let store = store()
        let model = model(store)
        let prescription = RoutinePrescription(
            exerciseID: row.id, scheme: .doubleProgression(sets: 3, minReps: 8, maxReps: 10, targetRPE: 7)
        )
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id], prescriptions: [prescription]))
        let original = try #require(model.exercises.first)
        let workingIndices = original.sets.indices.filter { !original.sets[$0].isWarmUp }
        model.setDone(true, set: original.sets[workingIndices[0]].id, in: original.id)
        model.exercises[0].sets[workingIndices[1]].reps = 9
        model.exercises[0].notes = "Seat position 4"

        #expect(await model.saveLoadIncrement("5", for: original.id))
        #expect(await store.progressionSettings(for: row.id)?.incrementKg == 5)
        let updated = try #require(model.exercises.first)
        #expect(updated.target.sets.map(\.weightKg) == [47.5, 45, 45])
        #expect(updated.workingSets.map(\.weightKg) == [47.5, 45, 45])
        #expect(updated.workingSets.map(\.reps) == [8, 9, 8])
        #expect(updated.target.sets.map(\.targetRPE) == [7, 7, 7])
        #expect(updated.workingSets[0].isDone)
        #expect(updated.notes == "Seat position 4")
    }

    @Test func failedIncrementSaveKeepsTheDraft() async throws {
        let model = model(store(), progression: UnwritableEquipmentSettings())
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id]))
        let original = try #require(model.exercises.first)
        #expect(await !model.saveLoadIncrement("5", for: original.id))
        #expect(model.exercises.first == original)
    }

    @Test func incrementEntryUsesTheCurrentWeightUnit() async throws {
        let unit = WeightUnit.pounds
        let store = store(weight: 100 * unit.kilogramsPerUnit)
        try await store.save(AthleteProfile(weightUnit: unit))
        let model = model(store)
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id]))
        let original = try #require(model.exercises.first)
        #expect(model.equipmentLoadText(for: original.id) == "5")
        #expect(await model.saveLoadIncrement("10", for: original.id))
        let targetWeight = try #require(model.exercises.first?.target.sets.first?.weightKg)
        #expect(abs(targetWeight / unit.kilogramsPerUnit - 90) < 0.001)
        #expect(await store.progressionSettings(for: row.id)?.incrementKg == 10 * unit.kilogramsPerUnit)
    }
}
