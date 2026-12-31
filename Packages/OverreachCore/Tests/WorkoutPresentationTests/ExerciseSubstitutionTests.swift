import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class SubstitutionDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
@Suite("Change exercise")
struct ExerciseSubstitutionTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench: Exercise
    private let pushUp: Exercise

    init() throws {
        bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        pushUp = try #require(ExerciseCatalog.builtIn.first { $0.name == "Push Up" })
    }

    private func model(_ store: TestStore, draft: SubstitutionDraftStore? = nil) -> WorkoutModel {
        let now = now
        return WorkoutModel(workouts: store, exercises: store, progression: store,
                            profiles: store, draftStore: draft, clock: { now })
    }

    @Test func goalRequiresReviewedPairConfirmedPurposeAndFeasibleDose() async throws {
        let custom = Exercise(name: "Custom press", primaryMuscles: [], isCustom: true)
        let store = TestStore(exercises: [bench, pushUp, custom])
        let model = model(store)
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        for focus: TrainingFocus? in [.hypertrophy, .strength, nil] {
            let feasible = focus != nil
            let tier: SubstitutionTier = focus == .hypertrophy ? .keepsGoal : .variation
            let choices = model.substitutionChoices(for: original, query: "", focus: focus, feasible: feasible)
            #expect(choices.first { $0.id == pushUp.id }?.tier == tier)
            #expect(choices.first { $0.id == custom.id }?.tier == .other)
            #expect(Set(choices.map(\.id)).count == choices.count)
        }
        #expect(model.substitutionChoices(for: original, query: "flexiones", focus: nil, feasible: false)
            .map(\.id) == [pushUp.id])
    }

    @Test func upperBackToLatRowExplainsChangedEmphasis() async throws {
        let upper = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bent Over Row (Barbell)" })
        let lat = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bent Over One Arm Row (Dumbbell)" })
        let model = model(TestStore(exercises: [upper, lat]))
        await model.start(Routine(name: "Pull", exerciseIDs: [upper.id]))
        let original = try #require(model.exercises.first)
        let choice = try #require(model.substitutionChoices(
            for: original, query: "", focus: .hypertrophy, feasible: true
        ).first)
        #expect(choice.tier == .variation)
        #expect(choice.explanation.contains("emphasis"))
    }

    @Test func explicitPriorityLiftPreventsHypertrophyEquivalenceClaim() async throws {
        let store = TestStore(exercises: [bench, pushUp])
        try await store.save(AthleteProfile(goal: TrainingGoal(kind: .strength, priorityLifts: [bench.id])))
        let model = model(store)
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let choice = try #require(model.substitutionChoices(
            for: original, query: "", focus: .hypertrophy, feasible: true
        ).first)
        #expect(choice.tier == .variation)
        #expect(choice.explanation.contains("barbell strength"))
    }

    @Test func editedPreviewShowsAcceptedRepsAndEffortAndCannotClaimGoalForInfeasibleDose() async throws {
        let store = TestStore(exercises: [bench, pushUp])
        let model = model(store)
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: pushUp, focus: .hypertrophy, feasible: true
        ))
        let edited = preview.edited(load: "100", unit: .pounds, reps: 12, rpe: 7.5)
        #expect(edited.replacement.target.sets.allSatisfy { $0.reps == 12 && $0.targetRPE == 7.5 })
        #expect(edited.replacement.workingSets.allSatisfy { $0.weightKg == nil })
        #expect(preview.edited(load: "", unit: .kilograms, reps: 2, rpe: 5).explanation
            == "Goal preservation is unconfirmed.")
        #expect(model.applySubstitution(edited, load: "100", difficulty: "Floor"))
        #expect(model.exercises[0].target == edited.replacement.target)
    }

    @Test func cancelIsPureAndUntouchedReplacementResumesAndSaves() async throws {
        let store = TestStore(exercises: [bench, pushUp])
        let draft = SubstitutionDraftStore()
        let first = model(store, draft: draft)
        await first.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        first.exercises[0].sets[0].editWeight(82)
        let original = try #require(first.exercises.first)
        let data = draft.data
        let preview = try #require(await first.substitutionPreview(
            for: original.id, substitute: pushUp, focus: .hypertrophy, feasible: true
        ))
        #expect(first.exercises == [original])
        #expect(draft.data == data)
        #expect(preview.replacement.workingSets.allSatisfy { $0.weightKg == nil })
        #expect(!first.applySubstitution(preview, load: "82", difficulty: ""))
        #expect(first.applySubstitution(preview, load: "82", difficulty: "Hands on bench"))
        #expect(first.exercises.count == 1)
        #expect(first.exercises[0].exercise.id == pushUp.id)
        let resumed = model(store, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises == first.exercises)
        let replacement = try #require(resumed.exercises.first)
        for set in replacement.workingSets { resumed.setDone(true, set: set.id, in: replacement.id) }
        #expect(await resumed.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.entries.map(\.exerciseID) == [pushUp.id])
        #expect(saved.entries.first?.notes == "Hands on bench")
        #expect(saved.entries.first?.sets.allSatisfy { $0.weightKg == nil } == true)
    }

    @Test func loggedWorkStaysOriginalAndPendingWorkDoesNotBecomeAMiss() async throws {
        let store = TestStore(exercises: [bench, pushUp])
        let model = model(store)
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let first = try #require(original.workingSets.first)
        model.setDone(true, set: first.id, in: original.id)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: pushUp, focus: .strength, feasible: true
        ))
        #expect(model.applySubstitution(preview, load: "", difficulty: "Floor"))
        #expect(model.exercises[0].workingSets.map(\.id) == [first.id])
        #expect(model.exercises[0].target.sets.count == 1)
        #expect(model.exercises[1].workingSets.count == original.workingSets.count - 1)
        #expect(model.exercises[0].isComplete)
        let replacement = model.exercises[1]
        for set in replacement.workingSets { model.setDone(true, set: set.id, in: replacement.id) }
        #expect(await model.finish())
        let saved = try #require(await store.sessions(from: now, to: now).first)
        #expect(saved.entries.map(\.exerciseID) == [bench.id, pushUp.id])
        #expect(saved.entries[0].recordedStrengthTarget?.sets.count == 1)
    }

    @Test func ownHistoryAndAvailableEquipmentDetermineLoadAndStalePreviewIsRejected() async throws {
        let dumbbell = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Dumbbell)" })
        let history = (1...2).map { day in
            StrengthSession(name: "Push", startedAt: now.addingTimeInterval(-Double(day) * 86_400), entries: [
                ExerciseEntry(exerciseID: dumbbell.id, sets: (0..<3).map { _ in
                    WorkoutSet(weightKg: 20, reps: 10, rpe: 8)
                })
            ])
        }
        let store = TestStore(exercises: [bench, dumbbell], sessions: history)
        let model = model(store)
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: dumbbell, focus: .hypertrophy, feasible: true
        ))
        #expect(preview.replacement.workingSets.first?.weightKg == 20)
        model.exercises[0].notes = "Changed after preview"
        #expect(!model.applySubstitution(preview, load: "17.5", difficulty: ""))
        let fresh = try #require(await model.substitutionPreview(
            for: original.id, substitute: dumbbell, focus: .hypertrophy, feasible: true
        ))
        #expect(model.applySubstitution(fresh, load: "17.5", difficulty: ""))
        #expect(model.exercises[0].workingSets.allSatisfy { $0.weightKg == 17.5 })
    }

    @Test func substitutionCannotRaiseTheSessionEffortCap() async throws {
        let dumbbell = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Dumbbell)" })
        let model = model(TestStore(exercises: [bench, dumbbell]))
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]), rotationRPECap: 6)
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: dumbbell, focus: .hypertrophy, feasible: true
        ))
        let edited = preview.edited(load: "10", unit: .kilograms, reps: 10, rpe: 9)
        #expect(edited.replacement.target.sets.allSatisfy { $0.targetRPE <= 6 })
    }

    @Test func cappedPreviewRejectsHigherEditedLoadAndGoalClaim() async throws {
        let squat = try #require(ExerciseCatalog.builtIn.first { $0.name == "Squat (Barbell)" })
        let legPress = try #require(ExerciseCatalog.builtIn.first { $0.name == "Leg Press" })
        let now = now
        let history = (1...2).map { day in
            StrengthSession(name: "Legs", startedAt: now.addingTimeInterval(-Double(day) * 86_400), entries: [
                ExerciseEntry(exerciseID: legPress.id, sets: [WorkoutSet(weightKg: 20, reps: 10, rpe: 6)])
            ])
        }
        let model = model(TestStore(exercises: [squat, legPress], sessions: history))
        await model.start(Routine(name: "Legs", exerciseIDs: [squat.id]), rotationRPECap: 6)
        let original = try #require(model.exercises.first)
        let choice = try #require(model.substitutionChoices(
            for: original, query: "", focus: .hypertrophy, feasible: true
        ).first)
        #expect(choice.tier == .variation)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: legPress, focus: .hypertrophy, feasible: true
        ))
        let edited = preview.edited(load: "40", unit: .kilograms, reps: 10, rpe: 9)
        #expect(edited.explanation == "Goal preservation is unconfirmed.")
        #expect(!edited.canApply(load: "40", difficulty: ""))
        #expect(!model.applySubstitution(edited, load: "40", difficulty: ""))
    }

    @Test func loadLimitsRespectAssistanceDirectionAfterEditing() async throws {
        let model = model(TestStore(exercises: [bench, pushUp]))
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: pushUp, focus: .hypertrophy, feasible: true
        ))
        var assisted = preview
        assisted.isAssisted = true
        assisted.loadLimitKg = 35
        #expect(!assisted.permitsLoad(kg: 10))
        #expect(!assisted.permitsLoad(kg: 30))
        #expect(assisted.permitsLoad(kg: 35))
        #expect(assisted.permitsLoad(kg: 40))
        var ordinary = assisted
        ordinary.isAssisted = false
        #expect(ordinary.permitsLoad(kg: 30))
        #expect(!ordinary.permitsLoad(kg: 40))
    }

    @Test func assistedHistoryEnforcesMinimumAfterEditing() async throws {
        let assisted = try #require(ExerciseCatalog.builtIn.first { $0.name == "Pull Up (Assisted)" })
        let now = now
        let history = (1...2).map { day in
            StrengthSession(name: "Pull", startedAt: now.addingTimeInterval(-Double(day) * 86_400), entries: [
                ExerciseEntry(exerciseID: assisted.id, sets: [WorkoutSet(weightKg: 30, reps: 10, rpe: 6)])
            ])
        }
        let model = model(TestStore(exercises: [bench, assisted], sessions: history))
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]), rotationRPECap: 6)
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: assisted, focus: .hypertrophy, feasible: true
        ))
        let edited = preview.edited(load: "10", unit: .kilograms, reps: 10, rpe: 9)
        #expect(!model.applySubstitution(edited, load: "10", difficulty: ""))
        if let limit = preview.loadLimitKg {
            #expect(preview.permitsLoad(kg: limit))
            #expect(preview.permitsLoad(kg: limit + 10))
        }
        #expect(edited.replacement.target.sets.allSatisfy { $0.targetRPE <= 6 })
    }

    @Test func effortModeKeepsTheStrictestCapAndEnteredLoad() async throws {
        let dumbbell = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Dumbbell)" })
        let model = model(TestStore(exercises: [bench, dumbbell]))
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        model.cycleOption = .byEffort
        let original = try #require(model.exercises.first)
        let preview = try #require(await model.substitutionPreview(
            for: original.id, substitute: dumbbell, focus: .hypertrophy, feasible: true
        ))
        #expect(preview.replacement.target.sets.allSatisfy { $0.targetRPE <= 7 })
        let edited = preview.edited(load: "20", unit: .kilograms, reps: 10, rpe: 9)
        #expect(edited.replacement.target.sets.allSatisfy { $0.targetRPE <= 7 })
        #expect(model.applySubstitution(edited, load: "20", difficulty: ""))
        #expect(model.exercises[0].target.sets.allSatisfy { $0.weightKg == nil })
        #expect(model.exercises[0].workingSets.allSatisfy { $0.weightKg == 20 })
        model.rotationRPECap = 6
        let second = try #require(await model.substitutionPreview(
            for: model.exercises[0].id, substitute: bench, focus: .hypertrophy, feasible: true
        ))
        #expect(second.maximumRPE == 6)
    }

    @Test func poundDisplayRespectsBothLoadBounds() async throws {
        let model = model(TestStore(exercises: [bench, pushUp]))
        await model.start(Routine(name: "Push", exerciseIDs: [bench.id]))
        let original = try #require(model.exercises.first)
        let dumbbell = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Dumbbell)" })
        let initial = try #require(await model.substitutionPreview(
            for: original.id, substitute: dumbbell, focus: .hypertrophy, feasible: true
        ))
        var replacement = initial.replacement
        replacement.sets[0].weightKg = 20
        func bounded(_ assisted: Bool) -> SubstitutionPreview {
            SubstitutionPreview(original: initial.original, replacement: replacement, basis: initial.basis,
                                explanation: initial.explanation, maximumRPE: nil, loadLimitKg: 20,
                                isAssisted: assisted)
        }
        for assisted in [false, true] {
            let preview = bounded(assisted)
            let locale = Locale(identifier: "es_ES")
            let arabic = preview.startingLoad(unit: .pounds, locale: Locale(identifier: "ar_EG"))
            #expect(preview.canApply(load: arabic, difficulty: "", unit: .pounds))
            let load = preview.startingLoad(unit: .pounds, locale: locale)
            #expect(load == (assisted ? "44,0925" : "44,0924"))
            #expect(preview.startingLoad(unit: .kilograms, locale: locale) == "20,0000")
            #expect(preview.canApply(load: load, difficulty: "", unit: .pounds))
            #expect(preview.canApply(load: load.replacingOccurrences(of: ",", with: "."),
                                     difficulty: "", unit: .pounds))
            #expect(!preview.canApply(load: assisted ? "44.0926,1" : "44,0924.1", difficulty: "", unit: .pounds))
            #expect(!preview.canApply(load: assisted ? "44,0924" : "44,0925", difficulty: "", unit: .pounds))
        }
        model.weightUnit = .pounds
        let preview = bounded(false)
        let load = preview.startingLoad(unit: .pounds, locale: Locale(identifier: "es_ES"))
        #expect(model.applySubstitution(preview, load: load, difficulty: ""))
        #expect(abs((model.exercises[0].workingSets[0].weightKg ?? 0) - 20) < 0.0001)
    }

    @Test func systemDecimalSeparatorsRoundTrip() {
        for separator in [",", "٫"] {
            let text = "44" + separator + "0925"
            #expect(abs((SubstitutionPreview.parsedLoad(text, unit: .pounds) ?? 0) - 20) < 0.0001)
        }
    }
}
