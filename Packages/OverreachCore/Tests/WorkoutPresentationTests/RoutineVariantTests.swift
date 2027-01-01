import Analytics
import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class VariantDraftStore: WorkoutDraftStore {
    var data: Data?
    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
@Suite("Adapted routine preview and start")
struct RoutineVariantTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 1)
    private let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let curl = Exercise(name: "Curl", primaryMuscles: [.biceps], equipment: .dumbbell)

    private var routine: Routine {
        Routine(name: "Lower B", exerciseIDs: [squat.id, curl.id], prescriptions: [
            .init(exerciseID: squat.id, scheme: .linearLoad(sets: 4, reps: 6, targetRPE: 8)),
        ])
    }

    private func profile(_ routine: Routine, reason: TrainingBlock.RoutineVariantReason = .deload) -> AthleteProfile {
        let variant = TrainingBlock.RoutineVariant(routineID: routine.id, reason: reason, exercises: [
            .init(exerciseID: squat.id, workingSets: 2, reps: 4, targetRPE: 6),
            .init(exerciseID: curl.id, omitted: true),
        ])
        var profile = AthleteProfile()
        profile.deloads = [.init(start: day, days: 7)]
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 3, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [
                                            .init(week: 1, setsMultiplier: 0.5, rpeOffset: -2,
                                                  routineVariants: [variant]),
                                        ])]
        return profile
    }

    private func model(_ store: TestStore, on day: CalendarDay, draft: VariantDraftStore? = nil) -> WorkoutModel {
        WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                     draftStore: draft, routines: store, clock: { day.startDate() })
    }

    @Test(arguments: [true, false])
    func lightChoiceStartsTheSelectedTargets(light: Bool) async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl], routines: [routine])
        let draft = VariantDraftStore()
        let first = model(store, on: day, draft: draft)
        await first.start(routine, offerLightChoice: true)
        let preview = try #require(first.routinePreview)
        #expect(preview.isLightChoice)
        #expect(preview.adapted.first?.explanation != nil)
        #expect(preview.original.first?.explanation == nil)
        #expect(preview.adapted.first?.sets != preview.original.first?.sets)
        var combined = try #require(preview.adaptedDrafts.first)
        let capExplanation = RoutinePreview.row(for: combined, format: .init()).explanation
        combined.target.reasons.append(.strengthMaintenance)
        #expect(RoutinePreview.row(for: combined, format: .init()).explanation == capExplanation)
        #expect(!first.isSessionActive)
        first.startPreviewedRoutine(adapted: light)
        let target = try #require(first.exercises.first?.target.sets.first)
        #expect(target.targetRPE == (light ? 6 : 8))
        #expect(first.rotationRPECap == (light ? 6 : nil))
        let resumed = model(store, on: day, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises.first?.target == first.exercises.first?.target)
        #expect(resumed.rotationRPECap == first.rotationRPECap)
    }

    @Test func existingRecoveryChoiceTakesPrecedenceOverLightCue() async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl], routines: [routine])
        try await store.save(profile(routine))
        let first = model(store, on: day)
        await first.start(routine, offerLightChoice: true)
        let preview = try #require(first.routinePreview)
        #expect(!preview.isLightChoice)
        first.startPreviewedRoutine(adapted: true)
        #expect(first.exercises.first?.target.sets.count == 2)
    }

    @Test func lightChoiceKeepsStricterCap() async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl], routines: [routine])
        let first = model(store, on: day)
        await first.start(routine, rotationRPECap: 5, offerLightChoice: true)
        first.startPreviewedRoutine(adapted: true)
        #expect(first.rotationRPECap == 5)
        #expect(first.exercises.first?.target.sets.allSatisfy { $0.targetRPE <= 5 } == true)
    }

    @Test(arguments: [TrainingBlock.RoutineVariantReason.deload, .returnAfterDeload, .returnAfterBreak])
    func previewStartsTheSameSetsAndOmitsAccessory(reason: TrainingBlock.RoutineVariantReason) async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl], routines: [routine])
        try await store.save(profile(routine, reason: reason))
        let model = model(store, on: day)
        await model.start(routine, rotationRPECap: 5)
        let preview = try #require(model.routinePreview)
        #expect(!model.isSessionActive)
        #expect(preview.original.count == 2 && preview.adapted.count == 2)
        #expect(preview.adapted[1].sets == ["Omitted"])
        model.startPreviewedRoutine(adapted: true)
        #expect(model.sessionRoutine?.id == routine.id)
        #expect(model.exercises.count == 1)
        let draft = try #require(model.exercises.first)
        #expect(draft.target.sets.count == 2)
        #expect(draft.target.sets.allSatisfy { $0.reps == 4 && $0.targetRPE == 5 })
        // The block's 0.5 multiplier was not applied a second time.
        #expect(draft.workingSets.count == 2)
    }

    @Test func originalAndPlainWeekKeepBasePrescription() async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl])
        try await store.save(profile(routine))
        let first = model(store, on: day)
        await first.start(routine)
        first.startPreviewedRoutine(adapted: false)
        #expect(first.exercises.first?.target.sets.count == 4)
        #expect(first.exercises.count == 2)
        let plain = model(store, on: day.adding(days: 7))
        await plain.start(routine)
        #expect(plain.routinePreview == nil && plain.isSessionActive)
        #expect(plain.exercises.first?.target.sets.count == 4)
    }

    @Test func resumedDraftKeepsDoseAndActualWorkDoesNotAdvanceProgression() async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl])
        try await store.save(profile(routine))
        let draft = VariantDraftStore()
        let first = model(store, on: day, draft: draft)
        await first.start(routine)
        first.startPreviewedRoutine(adapted: true)
        let before = try #require(first.exercises.first)
        let resumed = model(store, on: day.adding(days: 9), draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        #expect(resumed.exercises.first?.target == before.target)
        await resumed.setSessionFocus(.hypertrophy)
        #expect(resumed.exercises.first?.target.sets.map(\.reps) == [4, 4])
        let exercise = try #require(resumed.exercises.first)
        for set in exercise.workingSets { resumed.setDone(true, set: set.id, in: exercise.id) }
        #expect(await resumed.finish())
        let saved = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.routineID == routine.id)
        #expect(saved.entries.first?.sets.count == 2)
        #expect(saved.entries.first?.countsForProgression == false)
        #expect(resumed.summary?.rows.first?.outcome == .noTarget)
        #expect(resumed.summary?.rows.first?.details.contains(
            "Reduced session: not used for regular progression."
        ) == true)
        #expect(ExerciseExposure.history(of: squat.id, in: [saved]).isEmpty)
        #expect(await store.allRoutines().isEmpty)
        let next = model(store, on: day.adding(days: 10))
        await next.start(routine)
        #expect(next.exercises.first?.target.sets.count == 4)
        #expect(next.exercises.first?.target.sets.map(\.reps) == [6, 6, 6, 6])
    }

    @Test func timedSetsKeepDurations() async throws {
        let hold = Exercise(name: "Plank", primaryMuscles: [.core], progressionProfile: .isometric)
        let routine = Routine(name: "Core", exerciseIDs: [hold.id],
                              holds: [.init(exerciseID: hold.id, sets: 3, seconds: 30)])
        var profile = AthleteProfile()
        profile.declaredBlocks = [.init(focus: .strength, start: day, plannedWeeks: 2, isDeclared: true,
                                        routineIDs: [routine.id], weekAdjustments: [.init(week: 1, routineVariants: [
                                            .init(routineID: routine.id, reason: .returnAfterDeload,
                                                  exercises: [.init(exerciseID: hold.id, workingSets: 1)]),
                                        ])])]
        let store = TestStore(exercises: [hold])
        try await store.save(profile)
        let model = model(store, on: day)
        await model.start(routine)
        model.startPreviewedRoutine(adapted: true)
        #expect(model.exercises.first?.workingSets.map(\.durationSeconds) == [30])
        #expect(model.exercises.first?.workingSets.first?.reps == nil)
    }

    @Test func strengthBreakFollowUpOffersAnAcceptedReturnSession() async throws {
        let routine = routine
        let history = StrengthSession(name: routine.name, startedAt: day.adding(days: -21).startDate(),
                                      entries: [.init(exerciseID: squat.id, sets: [
                                        .init(weightKg: 80, reps: 6, rpe: 8),
                                      ])], routineID: routine.id)
        let store = TestStore(exercises: [squat, curl], sessions: [history], routines: [routine])
        var profile = profile(routine)
        profile.deloads = []
        profile.declaredBlocks[0].start = day.adding(days: -21)
        profile.declaredBlocks[0].plannedWeeks = 8
        profile.declaredBlocks[0].weekAdjustments = []
        try await store.save(profile)
        let routines = RoutinesModel(routines: store, exercises: store, profiles: store, workouts: store,
                                     clock: { day.startDate() })
        await routines.load()
        #expect(routines.returnAfterBreakDays == 21)
        let model = model(store, on: day)
        await model.start(routine, returnAfterBreakDays: routines.returnAfterBreakDays)
        #expect(model.routinePreview?.guidance != nil)
        #expect(!model.isSessionActive)
        model.startPreviewedRoutine(adapted: true)
        #expect(model.exercises.first?.target.sets.first?.targetRPE == 7)
        #expect(model.exercises.first?.target.reasons.first?.evidence.level == .heuristic)
        #expect(model.exercises.first?.target.reasons.count == 1)
        #expect(await store.profile() == profile)
    }

    @Test(arguments: [ExerciseProgressionProfile.assistedBodyweight, .bodyweightStrength])
    func assistedAndBodyweightLoggerKeepTheirLoadSemantics(profile: ExerciseProgressionProfile) async throws {
        let exercise = Exercise(name: "Pull-up", primaryMuscles: [.back], progressionProfile: profile)
        let load: Double? = profile == .assistedBodyweight ? 30 : nil
        let history = StrengthSession(name: "Pull", startedAt: day.adding(days: -2).startDate(),
                                      entries: [.init(exerciseID: exercise.id, sets: [
                                        .init(weightKg: load, reps: 6, rpe: 8),
                                      ])])
        let routine = Routine(name: "Pull", exerciseIDs: [exercise.id], prescriptions: [
            .init(exerciseID: exercise.id, scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8)),
        ])
        var storedProfile = AthleteProfile()
        storedProfile.declaredBlocks = [.init(
            focus: .strength, start: day, plannedWeeks: 2, isDeclared: true, routineIDs: [routine.id],
            weekAdjustments: [.init(week: 1, routineVariants: [
                .init(routineID: routine.id, reason: .deload,
                      exercises: [.init(exerciseID: exercise.id, workingSets: 1, reps: 4, targetRPE: 6)]),
            ])]
        )]
        let store = TestStore(exercises: [exercise], sessions: [history])
        try await store.save(storedProfile)
        let model = model(store, on: day)
        await model.start(routine)
        model.startPreviewedRoutine(adapted: true)
        let target = try #require(model.exercises.first?.target.sets.first)
        #expect((target.weightKg ?? 0) == (load ?? 0))
        #expect(target.reps == 4 && target.targetRPE == 6)
    }

    @Test func legacyCappedDraftStillDoesNotCountForProgression() async throws {
        let routine = routine
        let store = TestStore(exercises: [squat, curl])
        let draft = VariantDraftStore()
        let first = model(store, on: day, draft: draft)
        await first.start(routine, rotationRPECap: 6)
        let data = try #require(draft.data)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var exercises = try #require(object["exercises"] as? [[String: Any]])
        for index in exercises.indices { exercises[index].removeValue(forKey: "isReducedDay") }
        object["exercises"] = exercises
        object.removeValue(forKey: "dose")
        draft.data = try JSONSerialization.data(withJSONObject: object)
        let resumed = model(store, on: day, draft: draft)
        await resumed.load()
        await resumed.resumeSavedWorkout()
        for exercise in resumed.exercises {
            for set in exercise.workingSets { resumed.setDone(true, set: set.id, in: exercise.id) }
        }
        #expect(await resumed.finish())
        let session = try #require(await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(session.entries.allSatisfy { !$0.countsForProgression })
    }
}
