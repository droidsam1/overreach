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

    @Test func nonComparableLoadKeepsRepsAndCompletedSetsAndSurvivesResume() async throws {
        let store = store()
        let draft = EquipmentDraftStore()
        let model = model(store, draft: draft)
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id]))
        let original = try #require(model.exercises.first)
        let first = try #require(original.workingSets.first)
        model.setDone(true, set: first.id, in: original.id)
        let before = try #require(model.exercises.first)
        #expect(model.equipmentPreview(for: original.id, load: "20", differentEquipment: true) != nil)
        #expect(model.exercises.first == before) // opening, undoing or cancelling is unconfirmed
        model.useAvailableLoad("20", for: original.id, differentEquipment: true)
        let adjusted = try #require(model.exercises.first)
        #expect(adjusted.usesNonComparableWeight)
        #expect(adjusted.workingSets.map(\.reps) == original.workingSets.map(\.reps))
        #expect(adjusted.workingSets[0] == before.workingSets[0])
        #expect(adjusted.target.sets.map(\.weightKg) == [47.5, 20, 20])
        let resumed = self.model(store, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises.first?.usesNonComparableWeight == true)
        let pending = try #require(resumed.exercises.first)
        for set in pending.workingSets { resumed.setDone(true, set: set.id, in: pending.id) }
        #expect(await resumed.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.entries.first?.equipmentAdjustedTarget?.differentEquipment == true)
    }

    @Test func loadValidationPreservesZeroAndRejectsInvalidInput() async throws {
        let model = model(store())
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id]))
        let exercise = try #require(model.exercises.first)
        for input in ["", "invalid", "-1"] {
            #expect(model.equipmentPreview(for: exercise.id, load: input) == nil)
            model.useAvailableLoad(input, for: exercise.id, differentEquipment: false)
            #expect(model.exercises.first == exercise)
        }
        #expect(model.equipmentPreview(for: exercise.id, load: "0") != nil)
        model.useAvailableLoad("0", for: exercise.id, differentEquipment: false)
        #expect(model.exercises.first?.workingSets.map(\.weightKg) == [0, 0, 0])
    }

    @Test func availableLoadUsesPoundsAndNonComparableModeIsMachineOnly() async throws {
        let store = store()
        try await store.save(AthleteProfile(weightUnit: .pounds))
        let model = model(store)
        await model.start(Routine(name: "Pull", exerciseIDs: [row.id]))
        let exercise = try #require(model.exercises.first)
        model.useAvailableLoad("45.5", for: exercise.id, differentEquipment: true)
        let weight = try #require(model.exercises.first?.target.sets.first?.weightKg)
        #expect(abs(weight - 45.5 * WeightUnit.pounds.kilogramsPerUnit) < 0.001)
        let barbell = Exercise(name: "Row", primaryMuscles: [.back], equipment: .barbell)
        let otherStore = TestStore(exercises: [barbell])
        let otherModel = self.model(otherStore)
        await otherModel.start(Routine(name: "Pull", exerciseIDs: [barbell.id]))
        let other = try #require(otherModel.exercises.first)
        #expect(!other.canUseNonComparableWeight)
        #expect(otherModel.equipmentPreview(for: other.id, load: "20", differentEquipment: true) == nil)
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
