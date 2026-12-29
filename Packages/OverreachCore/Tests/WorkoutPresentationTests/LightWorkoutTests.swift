import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class DraftStore: WorkoutDraftStore {
    var data: Data?

    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
@Suite("Light workout rebuilds")
struct LightWorkoutTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    enum Rebuild: CaseIterable {
        case sessionFocus, settings, loadIncrement, addedExercise, substitution
    }

    @Test(arguments: Rebuild.allCases, [false, true])
    func rebuildKeepsTheLightLoad(_ rebuild: Rebuild, resumed: Bool) async throws {
        let store = store()
        let draft = DraftStore()
        var workout = model(store: store, draft: draft)
        await workout.start(routine, offerLightChoice: true)
        workout.startPreviewedRoutine(adapted: true)
        #expect(load(workout.exercises.first) == 90)
        if resumed {
            workout = model(store: store, draft: draft)
            await workout.load()
            await workout.resumeSavedWorkout()
        }

        let rebuilt: DraftExercise?
        switch rebuild {
        case .sessionFocus:
            await workout.setSessionFocus(.hypertrophy)
            rebuilt = workout.exercises.first
        case .settings:
            try await store.save(
                ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 9), incrementKg: 2.5),
                for: squat.id
            )
            await workout.applySettingsChanges()
            #expect(workout.exercises.first?.appliedSettings != nil)
            rebuilt = workout.exercises.first
        case .loadIncrement:
            let id = try #require(workout.exercises.first?.id)
            #expect(await workout.saveLoadIncrement("5", for: id))
            rebuilt = workout.exercises.first
        case .addedExercise:
            await workout.add(bench)
            rebuilt = workout.exercises.last
        case .substitution:
            let id = try #require(workout.exercises.first?.id)
            let preview = await workout.substitutionPreview(for: id, substitute: bench, focus: nil, feasible: true)
            rebuilt = preview?.replacement
        }

        #expect(load(rebuilt) == 90)
        #expect(rebuilt?.target.sets.first?.targetRPE == 6)
    }

    @Test func originalChoiceAndNextSessionKeepTheFullLoad() async {
        let workout = model(store: store(), draft: DraftStore())
        await workout.start(routine, offerLightChoice: true)
        workout.startPreviewedRoutine(adapted: true)
        workout.discard()
        await workout.start(routine, offerLightChoice: true)
        workout.startPreviewedRoutine(adapted: false)
        await workout.setSessionFocus(.hypertrophy)
        #expect(load(workout.exercises.first) == 97.5)
    }

    enum WeekDose: CaseIterable {
        case deload, plannedWeek
    }

    @Test(arguments: WeekDose.allCases, [false, true])
    func originalChoiceKeepsTheWeekDose(_ week: WeekDose, resumed: Bool) async throws {
        let store = store()
        let draft = DraftStore()
        let day = CalendarDay(now)
        var profile = AthleteProfile()
        switch week {
        case .deload:
            profile.deloads = [DeloadRecord(start: day, days: 7)]
        case .plannedWeek:
            profile.declaredBlocks = [TrainingBlock(
                focus: .strength, start: day, plannedWeeks: 2, isDeclared: true,
                weekAdjustments: [.init(week: 1, setsMultiplier: 0.5, rpeOffset: -2)]
            )]
        }
        try await store.save(profile)
        var workout = model(store: store, draft: draft)
        await workout.start(routine, offerLightChoice: true)
        workout.startPreviewedRoutine(adapted: false)
        let target = try #require(workout.exercises.first?.target)
        #expect(target.sets.count == 2)
        if resumed {
            workout = model(store: store, draft: draft)
            await workout.load()
            await workout.resumeSavedWorkout()
        }

        await workout.setSessionFocus(.hypertrophy)

        #expect(workout.exercises.first?.target.sets == target.sets)
        #expect((workout.deloadNotice != nil) == (week == .deload))
    }

    private var routine: Routine {
        Routine(name: "A", exerciseIDs: [squat.id], prescriptions: [
            RoutinePrescription(exerciseID: squat.id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 9))
        ])
    }

    private func load(_ exercise: DraftExercise?) -> Double? {
        exercise?.target.sets.first?.weightKg
    }

    private func store() -> TestStore {
        let sessions = (1...2).map { days in
            StrengthSession(
                name: "A", startedAt: now.addingTimeInterval(-Double(days) * 86_400),
                entries: [squat, bench].map { exercise in
                    ExerciseEntry(exerciseID: exercise.id, sets: (0..<4).map { _ in
                        WorkoutSet(weightKg: 97.5, reps: 7, rpe: 9)
                    })
                }
            )
        }
        return TestStore(exercises: [squat, bench], sessions: sessions, routines: [routine])
    }

    private func model(store: TestStore, draft: DraftStore) -> WorkoutModel {
        let date = now
        return WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, draftStore: draft,
            clock: { date }
        )
    }
}
